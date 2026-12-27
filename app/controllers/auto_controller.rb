class AutoController < ApplicationController
  include AutoRoutable, Parameterizable, Resourced, Authorizable, Api, JsonApi

  API_STYLES = %i[ simple jsonapi ].freeze

  # A frame and a JSON body both go out bare.
  layout -> { request.headers["Turbo-Frame"].present? || api_request? ? false : "auto" }

  helper_method :resource, :resources, :permitted_attributes, :table_attributes, :cancel_url, :parent_record, :pagination

  # The views of a nested controller are the model's: Clients::InvoicesController
  # renders app/views/invoices/ before app/views/auto/, as InvoicesController does.
  def _prefixes
    @_prefixes ||= begin
      prefixes = super
      [ prefixes.first, model.model_name.collection, *prefixes.drop(1) ].uniq
    end
  end

  # Every whitespace-separated term must match some searchable column: "jack black"
  # finds the person whose first_name holds jack and last_name holds black, where a
  # single %jack black% pattern never could. The columns are the model's own string
  # and text columns and those of the associations the index reads through
  # (`includes:`), so a name that lives on the record's contact is searched where
  # it is shown. A self-join is aliased by Rails and not reached.
  # viewer: whose search this is; a column its field policy withholds from them is
  # not matched, or a person could recover a number they may not read by searching
  # for its digits. The signed-in person by default; nobody means every column.
  def self.search_in_scope(model, scope, query, through: [], viewer: (Current.user if defined?(Current)))
    columns = searchable_columns(model, viewer: viewer)
    through.flat_map { |association| association.is_a?(Hash) ? association.keys : association }.each do |name|
      reflection = model.reflect_on_association(name)
      next if reflection.polymorphic? || reflection.klass.table_name == model.table_name

      columns += searchable_columns(reflection.klass, viewer: viewer)
      scope = scope.left_joins(name)
      scope = scope.distinct if reflection.collection?
    end
    return scope.none if columns.empty?

    any_column_matches = columns.map { |column| "LOWER(#{column}) LIKE :term" }.join(" OR ")
    query.to_s.downcase.split.reduce(scope) do |narrowed, term|
      narrowed.where(any_column_matches, term: "%#{term}%")
    end
  end

  # Above an index, one dropdown for each enum of the model: a value chosen in one
  # keeps only the records that hold it. An index of the app's own passes its scope
  # through this as well as search_in_scope, or its dropdowns change nothing.
  def self.filter_in_scope(model, scope, params)
    model.defined_enums.each_key.reduce(scope) do |filtered, enum_name|
      params[enum_name].present? ? filtered.where(enum_name => params[enum_name]) : filtered
    end
  end

  def self.searchable_columns(model, viewer: nil)
    # array? is PostgreSQL's column asking; another adapter has no arrays to skip.
    secret = Auto::ModelIntrospection.for(model).secret_columns
    model.columns.select { |c| c.type.in?(%i[string text]) && !(c.respond_to?(:array?) && c.array?) }
      .reject { |c| secret.include?(c.name.to_sym) }
      .reject { |c| viewer && field_withheld_from?(model, c.name, viewer) }
      .map { |c| "#{model.table_name}.#{c.name}" }
  end
  private_class_method :searchable_columns

  # A field rule judged for the viewer on a blank record: a role answers as it would
  # anywhere; an owner atom, which needs the record, fails closed and the column is
  # not searched.
  def self.field_withheld_from?(model, column, viewer)
    return false unless model.respond_to?(:_fusion_expanded_field_rules)

    rule = model._fusion_expanded_field_rules[column.to_sym]
    rule && !FusionPolicy.evaluate_rule(model.new, rule, viewer)
  end
  private_class_method :field_withheld_from?

  def self.searchable_resources
    root_routes.filter_map do |route|
      controller_class = route_to_controller_class(route)
      next unless controller_class&.searchable

      { name: route[:name], controller: controller_class, model: controller_class.model }
    end
  end

  def self.route_to_controller_class(route)
    name = route[:controller].presence || route[:name].to_s
    klass = "#{name.camelize}Controller".safe_constantize
    # Only treat genuine AutoControllers as auto-controllers. A same-named plain
    # controller (e.g. the app's auth UsersController) must never be introspected
    # for `searchable`/`model`/`sidebar_icon`.
    klass if klass.is_a?(Class) && klass < AutoController
  end

  # The AutoController that manages this model, by its registered root route — so
  # links resolve to a custom-named controller's route (e.g. User ->
  # ManagedUsersController -> /managed-users/:id) instead of the model's
  # conventional route. nil when the model has no top-level auto-controller.
  def self.controller_for_model(model)
    root_routes.each do |route|
      klass = route_to_controller_class(route)
      return klass if klass && klass.model == model
    end
    nil
  end

  def index
    authorize_index!
    scope = policy_scoped(resource_scope).all
    scope = scope.includes(*includes) if includes.present?
    scope = scope.includes(*reference_associations) if api_request? && reference_associations.any?
    scope = search(scope, params[:q]) if params[:q].present?
    scope = self.class.filter_in_scope(model, scope, params)

    page_size = self.class.per_page
    # to_s first: ?page[]=1 is a client's mistake, not a 500.
    current_page = [ params[:page].to_s.to_i, 1 ].max

    records = scope.limit(page_size + 1).offset((current_page - 1) * page_size).to_a
    has_next = records.size > page_size
    self.resources = has_next ? records.first(page_size) : records
    @pagination = { current_page: current_page, per_page: page_size, has_prev: current_page > 1, has_next: has_next, total_count: scope.count }
    set_next_page_link if api_request?
  end

  def show
    self.resource = resource_scope.find(params[:id])
    authorize_resource!(:visible)
    # The record and the records it names: a renamed parent changes the page and
    # the body, though not the record's own timestamp. The viewer too: a field
    # policy makes the page theirs, so another viewer's tag must not validate it.
    # And what the tabs show of each collection: a child added, removed or changed
    # does not touch the record.
    if perform_caching || api_request?
      records = [ resource, *Auto::Representation.new(resource, controller: self.class).references.values.compact, Current.user ]
      fresh_when etag: [ records, collection_versions ], last_modified: records.compact.filter_map { it.try(:updated_at) }.max
    end
  end

  def new
    self.resource = resource_scope.new(prefill_params)
    authorize_creation!(resource)
    render :inline_new, layout: false if params[:inline].present?
  end

  def create
    # The record as submitted is what the policy judges, so the values sent are
    # checked as well as the right to create.
    # Built from the model with the scope's own conditions, not through the scope: a
    # record built through a parent's association joins it unsaved, and anything that
    # then saves the parent, such as a child's callback updating a total, saves it as
    # a second record.
    authorize_creation!(model.where(resource_scope.where_values_hash).new(resource_params))
    # Created through the scope rather than saved beside it: a record built off a
    # many-to-many collection and then saved on its own persists with no join row,
    # so it would leave its parent silently. The values are assigned once it has
    # joined its parent, as they are on the copy the policy judged: Rails assigns a
    # new record's attributes before its association sets the parent, and nested
    # attributes for that parent would otherwise build a second one.
    self.resource = resource_scope.create { it.assign_attributes(resource_params) }
    if api_request?
      return resource.persisted? ? render(:show, status: :created, location: helpers.record_url_for(resource)) : render_api_errors
    end

    if resource.persisted?
      if params[:inline].present?
        render :inline_created, layout: false
      else
        respond_to do |format|
          format.turbo_stream do
            if template_exists?(action_name, _prefixes, false, [], formats: [:turbo_stream])
              render action_name.to_sym
            else
              redirect_to after_save_url, notice: "#{resource_name} was successfully created.", status: :see_other
            end
          end
          format.html { redirect_to after_save_url, notice: "#{resource_name} was successfully created." }
        end
      end
    else
      if params[:inline].present?
        render :inline_new, layout: false, status: :unprocessable_entity
      else
        render :new, status: :unprocessable_entity
      end
    end
  end

  def edit
    self.resource = resource_scope.find(params[:id])
    authorize_resource!(:editable)
    resource.assign_attributes(prefill_params)
    render :inline_edit, layout: false if params[:inline].present?
  end

  def update
    self.resource = resource_scope.find(params[:id])
    authorize_resource!(:editable)
    # Checked again with the values submitted: the right to edit a record is not
    # the right to give it any values, such as another owner.
    resource.assign_attributes(resource_params)
    authorize_resource!(:editable)
    saved = resource.save
    return(saved ? render(:show) : render_api_errors) if api_request?

    if saved
      if params[:inline].present?
        render :inline_updated, layout: false
      else
        respond_to do |format|
          format.turbo_stream do
            if template_exists?(action_name, _prefixes, false, [], formats: [:turbo_stream])
              render action_name.to_sym
            else
              redirect_to after_save_url, notice: "#{resource_name} was successfully updated.", status: :see_other
            end
          end
          format.html { redirect_to after_save_url, notice: "#{resource_name} was successfully updated." }
        end
      end
    else
      if params[:inline].present?
        render :inline_edit, layout: false, status: :unprocessable_entity
      else
        render :edit, status: :unprocessable_entity
      end
    end
  end

  def destroy
    self.resource = resource_scope.find(params[:id])
    authorize_resource!(:destroyable)
    resource.destroy!
    return head :no_content if api_request?

    respond_to do |format|
      format.turbo_stream do
        if template_exists?(action_name, _prefixes, false, [], formats: [:turbo_stream])
          render action_name.to_sym
        else
          redirect_to url_for(action: :index), notice: "#{resource_name} was successfully destroyed.", status: :see_other
        end
      end
      format.html { redirect_to url_for(action: :index), notice: "#{resource_name} was successfully destroyed." }
    end
  end

  private

  # What the page shows of each collection: how many records it holds, which a partial
  # of the application's own may count, how many of them the user may see, which its
  # tab counts, and those records themselves, where the tab draws them with the page.
  def collection_versions
    Auto::ModelIntrospection.collections_on(model, ignoring: self.class.ignore_has_many.map(&:to_sym)).map do |association|
      drawn = !api_request? && helpers.nested_index_path_for(resource, association).nil?

      [ resource.public_send(association.name).size, Authorizable.visible_children_count(resource, association),
        (Authorizable.visible_children(resource, association).to_a if drawn) ]
    end
  end

  def pagination
    @pagination
  end

  def search(scope, query)
    self.class.search_in_scope(model, scope, query, through: includes)
  end

  def resource_params
    # A resource whose creation takes no input posts no params key of its own.
    body = params.fetch(model.model_name.param_key, {})
    # A scalar under the key is a hand-crafted request, and the answer is 400.
    raise ActionController::BadRequest, "#{model.model_name.param_key} must be an object" unless body.is_a?(ActionController::Parameters)

    body.permit(permitted_params).except(*unwritable_attributes).tap do |permitted|
      # The form only offers descendants, so a base or garbage type here is a
      # hand-crafted request, not a person's mistake worth a validation message.
      if (type = permitted[model.inheritance_column]).present? && type_choices.none? { |_label, sti_name| sti_name == type }
        raise ActionController::BadRequest, "#{type.inspect} is not a creatable type of #{model.name}"
      end
      refuse_foreign_polymorphic_types(permitted)
    end
  end

  # The typeahead offers only the classes the association can point at, so any
  # other class here was typed into the request by hand. Refused whole: dropping
  # the type alone would store an id with no class to read it by.
  def refuse_foreign_polymorphic_types(permitted)
    model.reflect_on_all_associations(:belongs_to).select(&:polymorphic?).each do |association|
      type = permitted[association.foreign_type]
      next if type.blank?

      allowed = Auto::ModelIntrospection.polymorphic_targets(association.name).map(&:polymorphic_name)
      unless allowed.include?(type)
        raise ActionController::BadRequest, "#{type.inspect} is not a class #{model.name}##{association.name} can point at"
      end
    end
  end

  # A field the signed-in person may not read is not theirs to write either: the
  # form leaves it out, and a request that names it anyway is read as if it hadn't.
  def unwritable_attributes
    subject = resource || model.new
    return [] unless defined?(FusionPolicy::ForbiddenField)

    permitted_attributes.select { |attribute| subject.public_send(attribute).is_a?(FusionPolicy::ForbiddenField) }.map(&:to_s)
  end

  # Pre-fill for the new and edit forms — a proposed record or change (e.g. an agent
  # drafting a form for a human to review and submit) arrives through the same permit
  # filter as create/update, so a proposer can only fill what the form could accept.
  # A bare `new` stays empty; a bare `edit` shows the record as it stands.
  def prefill_params
    return {} unless params.key?(model.model_name.param_key)
    resource_params
  end
end
