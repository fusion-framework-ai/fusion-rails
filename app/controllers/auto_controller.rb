class AutoController < ApplicationController
  include AutoRoutable, Parameterizable, Resourced, Authorizable

  layout -> { request.headers["Turbo-Frame"].present? ? false : "auto" }

  helper_method :resource, :resources, :permitted_attributes, :table_attributes, :cancel_url, :parent_record, :pagination

  # Every whitespace-separated term must match some searchable column: "jack black"
  # finds the person whose first_name holds jack and last_name holds black, where a
  # single %jack black% pattern never could. The columns are the model's own string
  # and text columns and those of the associations the index reads through
  # (`includes:`), so a name that lives on the record's contact is searched where
  # it is shown. A self-join is aliased by Rails and not reached.
  def self.search_in_scope(model, scope, query, through: [])
    columns = searchable_columns(model)
    through.flat_map { |association| association.is_a?(Hash) ? association.keys : association }.each do |name|
      reflection = model.reflect_on_association(name)
      next if reflection.polymorphic? || reflection.klass.table_name == model.table_name

      columns += searchable_columns(reflection.klass)
      scope = scope.left_joins(name)
      scope = scope.distinct if reflection.collection?
    end
    return scope if columns.empty?

    any_column_matches = columns.map { |column| "LOWER(#{column}) LIKE :term" }.join(" OR ")
    query.to_s.downcase.split.reduce(scope) do |narrowed, term|
      narrowed.where(any_column_matches, term: "%#{term}%")
    end
  end

  def self.searchable_columns(model)
    model.columns.select { |c| c.type.in?(%i[string text]) && !c.array? }.map { |c| "#{model.table_name}.#{c.name}" }
  end
  private_class_method :searchable_columns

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
    scope = search(scope, params[:q]) if params[:q].present?
    scope = filter_enums(scope)

    page_size = self.class.per_page
    current_page = [ params[:page].to_i, 1 ].max

    records = scope.limit(page_size + 1).offset((current_page - 1) * page_size).to_a
    has_next = records.size > page_size
    self.resources = has_next ? records.first(page_size) : records
    @pagination = { current_page: current_page, per_page: page_size, has_prev: current_page > 1, has_next: has_next, total_count: scope.count }
  end

  def show
    self.resource = resource_scope.find(params[:id])
    authorize_resource!(:visible)
    fresh_when(resource) if perform_caching
  end

  def new
    authorize_creation!
    self.resource = resource_scope.new(prefill_params)
    render :inline_new, layout: false if params[:inline].present?
  end

  def create
    authorize_creation!
    # Created through the scope rather than saved beside it: a record built off a
    # many-to-many collection and then saved on its own persists with no join row,
    # so it would leave its parent silently.
    self.resource = resource_scope.create(resource_params)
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
    if resource.update(resource_params)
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

  def pagination
    @pagination
  end

  def filter_enums(scope)
    model.defined_enums.each_key do |enum_name|
      value = params[enum_name]
      scope = scope.where(enum_name => value) if value.present?
    end
    scope
  end

  def search(scope, query)
    self.class.search_in_scope(model, scope, query, through: includes)
  end

  def resource_params
    # A resource whose creation takes no input posts no params key of its own.
    params.fetch(model.model_name.param_key, {}).permit(permitted_params).tap do |permitted|
      # The form only offers descendants, so a base or garbage type here is a
      # hand-crafted request, not a person's mistake worth a validation message.
      if (type = permitted[model.inheritance_column]).present? && type_choices.none? { |_label, sti_name| sti_name == type }
        raise ActionController::BadRequest, "#{type.inspect} is not a creatable type of #{model.name}"
      end
    end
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
