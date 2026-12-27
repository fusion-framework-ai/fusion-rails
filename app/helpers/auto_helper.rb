module AutoHelper
  def controller_model
    controller.model
  end

  def key_attributes
    controller.class.key_attributes
  end

  # An enum column, or an attribute the model asked to be badged for a value no enum
  # could hold — a status derived from the clock, say. Custom controllers render auto
  # views too and never declared it, hence the respond_to?.
  def render_as_badge?(record_class, attribute_name)
    return true if record_class.defined_enums.key?(attribute_name.to_s)

    controller.class.respond_to?(:render_as_badge) &&
      controller.class.render_as_badge.map(&:to_s).include?(attribute_name.to_s)
  end

  # Words a title leaves in lower case after its first word, so a value such as
  # "risk_and_compliance_officer" reads "Risk and Compliance Officer".
  MINOR_WORDS = %w[ a an and as at but by for from in nor of on or the to with ].freeze

  def badge_label(value)
    first, *rest = value.to_s.titleize.split(" ")
    [ first, *rest.map { MINOR_WORDS.include?(it.downcase) ? it.downcase : it } ].join(" ")
  end

  # The first option of an enum's filter. A name that ends in a preposition, such as
  # "checked_by", has no plural, so it reads "Checked by anyone".
  def enum_filter_prompt(enum_name)
    name = enum_name.to_s.humanize
    name.match?(/ (by|to)\z/) ? "#{name} anyone" : "All #{name.pluralize}"
  end

  def key_info_provided?
    key_attributes.present?
  end

  def field_groups
    controller.class.field_groups
  end

  def field_groups_provided?
    field_groups.present?
  end

  def ungrouped_attributes
    return permitted_attributes unless field_groups_provided?
    permitted_attributes - field_groups.values.flatten
  end

  def show_key_attributes
    return key_attributes unless resource.respond_to?(:name) && resource.name.present?
    key_attributes - [:name]
  end

  def has_many_associations
    Auto::ModelIntrospection.collections_on(controller_model,
      ignoring: controller.class.ignore_has_many.map(&:to_sym))
  end

  # has_many associations whose collection the current user is allowed to view.
  def viewable_has_many_associations
    has_many_associations.select do |association|
      authorized_to_view_index?(association.klass) && nested_controller_serves?(resource, association)
    end
  end

  # Whether the nested controller answers for this parent: the parent is in its
  # parent_scope, and the user passes its authorized_by_parent verb. A tab it would
  # refuse is left off, and with it the New button.
  def nested_controller_serves?(parent, association)
    child = resolve_child_controller(association)
    return true unless child

    return false if child.parent_scope && !child.parent_scope.call(parent.class).exists?(parent.id)
    return false if child.authorized_by_parent && !FusionPolicy.check(Current.user, parent, child.authorized_by_parent).authorized?

    true
  end

  def tabs_required?
    viewable_has_many_associations.any? || key_info_provided? || field_groups_provided?
  end

  # The records a tab lists, and how many: those the child's own policy shows the user.
  def association_records_for(resource, association)
    AutoController::Authorizable.visible_children(resource, association)
  end

  def association_count_for(resource, association)
    AutoController::Authorizable.visible_children_count(resource, association)
  end

  # --- fusion-policy authorization (soft) -----------------------------------
  # A model without a policy offers nothing: its controller refuses every action.

  def fusion_policy_enforced?(model)
    AutoController::Authorizable.policy_defined?(model)
  end

  def authorized_to_view_index?(model)
    return false unless fusion_policy_enforced?(model)

    model.viewable_by?(Current.user)
  end

  # Whether the controller draws this action at all. `only:` narrows the routes,
  # and a hand-written controller has only the actions it defines, so a button
  # offering another action would link nowhere.
  def auto_action?(action)
    actions = controller.class.try(:offered_actions)
    actions.nil? || actions.include?(action)
  end

  def authorized_to_create?(model)
    return false unless fusion_policy_enforced?(model)

    model.new.creatable_by?(Current.user)
  end

  def authorized_to_edit?(record)
    return false unless fusion_policy_enforced?(record.class)

    record.editable_by?(Current.user)
  end

  def authorized_to_view?(record)
    AutoController::Authorizable.viewable?(record, Current.user)
  end

  # A related record as the viewer may read it: the record, or the sentinel a field
  # policy hands back, when their policy hides the record itself. Outside an app,
  # as in a plain helper test, there is no policy or viewer to ask.
  def record_or_restricted(record)
    return record if record.nil? || restricted?(record)
    return record unless defined?(AutoController::Authorizable) && defined?(Current)

    authorized_to_view?(record) ? record : FusionPolicy::ForbiddenField.new
  end

  def authorized_to_destroy?(record)
    return false unless fusion_policy_enforced?(record.class)

    record.destroyable_by?(Current.user)
  end

  def auto_field(form, attribute)
    builder = Auto::Fieldset.new(form, attribute, model: controller_model)
    field(label: builder.label, for: form.field_id(attribute)) { builder.input }
  end

  # record: the one being edited; a field its policy withholds from the signed-in
  # person is left out of the form, as it is left out of the page.
  def form_attributes_for(model, permitted_attributes, record: nil)
    fields = Auto::ModelIntrospection.for(model).form_attributes(permitted_attributes)
    return fields unless record

    fields.reject { |attribute_name, _association| restricted?(record.public_send(attribute_name)) }
  end

  def table_columns_for(model, attribute_names)
    Auto::ModelIntrospection.for(model).visible_columns(attribute_names)
  end

  def column_header_for(model, attribute_name)
    Auto::ModelIntrospection.for(model).column_header(attribute_name)
  end

  def table_cell(record, attribute_name, first_column: false)
    Auto::TableCell.new(self, record, attribute_name, first_column: first_column).render
  end

  def card_cell(record, attribute_name)
    Auto::CardCell.new(self, record, attribute_name).render
  end

  # A row of a model that guards fields, or that names a parent, renders differently
  # per viewer: a parent one viewer may not see is [restricted] for them alone. Its
  # cache entry is that viewer's; a model with neither shares one row with all.
  def cache_viewer_for(model)
    return unless defined?(Current)

    guarded = model.respond_to?(:fusion_policy_field_rules) && model.fusion_policy_field_rules.any?
    Current.user if guarded || model.reflect_on_all_associations(:belongs_to).any?
  end

  # What a field policy hands back in place of a value the viewer may not read.
  def restricted?(value)
    defined?(FusionPolicy::ForbiddenField) && value.is_a?(FusionPolicy::ForbiddenField)
  end

  def detail_field(record, attribute_name)
    Auto::DetailField.new(self, record, attribute_name).render
  end

  def system_attributes_for(model)
    Auto::SystemField.attributes_for(model)
  end

  def system_field(record, attribute_name)
    Auto::SystemField.new(self, record, attribute_name).render
  end

  # The inline new form behind the New button beside a field, or nil when there is
  # none to open: the model has no auto controller, that controller does not create,
  # or the viewer may not. A hand-written controller of the conventional name is not
  # one; its new page was never written for the dialog.
  def inline_new_url_for(klass)
    controller_class = AutoController.controller_for_model(klass) || AutoController.controller_for_model(klass.base_class)
    return unless controller_class && (%i[ new create ] - controller_class.offered_actions).empty? && authorized_to_create?(klass)

    url_for(controller: "/#{controller_class.controller_path}", action: :new, inline: 1)
  rescue ActionController::UrlGenerationError
    nil
  end

  def typeahead_belongs_to?(association)
    association.polymorphic? || controller.class.try(:typeahead_belongs_to).to_a.map(&:to_sym).include?(association.name.to_sym)
  end

  def typeahead_url_for(association)
    if association.polymorphic?
      fusion_typeahead_path(polymorphic_type: association.name.to_s.camelize)
    else
      fusion_typeahead_path(type: association.klass.name)
    end
  end

  def auto_home_path
    root_path
  end

  def index_breadcrumbs
    breadcrumb_base + [[resource_name_plural, nil]]
  end

  def show_breadcrumbs
    breadcrumb_base + [[breadcrumb_label(resource), nil]]
  end

  def edit_breadcrumbs
    breadcrumb_base + [
      [breadcrumb_label(resource), url_for(action: :show, id: resource)],
      ["Edit", nil]
    ]
  end

  # A controller drawing only new and create has no index to point at, so the
  # collection is named rather than linked.
  def new_breadcrumbs
    breadcrumb_base + [
      [resource_name_plural, (url_for(action: :index) if auto_action?(:index))],
      ["New", nil]
    ]
  end

  # The name the page calls a model: the rendering controller's own when the model
  # is its own (an overdue invoice on the overdue invoices page), else the name its
  # auto controller gave it, else the model's.
  def display_name_for(klass)
    return controller.class.display_name if controller.class.try(:model) == klass && controller.class.display_name

    AutoController.controller_for_model(klass)&.display_name || klass.model_name.human
  end

  # A record is named in its breadcrumb as its links name it: its name, title, label
  # or email address, whichever it has. Without one, its model and id.
  def breadcrumb_label(record)
    method = Auto::ModelIntrospection.display_method(record.class)
    label = record.public_send(method) unless method == :id
    label.present? ? label.to_s : "#{display_name_for(record.class)} #{record.id}"
  end

def search_form_url(model, parent: nil)
    if parent
      polymorphic_path([parent, model])
    else
      url_for(action: :index)
    end
  rescue ActionController::UrlGenerationError, NoMethodError
    nil
  end

  def record_path_for(record, parent: nil)
    # Nested collections route through their parent. A top-level collection links
    # via the *current* controller's show action, not polymorphic_path(record) —
    # the latter infers the route from the model, which is wrong when the
    # controller is registered under a custom name (e.g. ManagedUsersController).
    if parent
      polymorphic_path([parent, record])
    else
      url_for(action: :show, id: record)
    end
  rescue ActionController::UrlGenerationError, NoMethodError
    nil
  end

  # Path to a record's show page via its registered auto-controller route
  # (handles custom controller names), falling back to the model's conventional
  # polymorphic route when the model has no top-level auto-controller.
  def auto_record_path(record)
    klass = AutoController.controller_for_model(record.class)
    return polymorphic_path(record) unless klass

    url_for(controller: "/#{klass.controller_path}", action: :show, id: record)
  rescue ActionController::UrlGenerationError, NoMethodError
    nil
  end

  def display_method_for(klass)
    Auto::ModelIntrospection.display_method(klass)
  end

  def child_attribute_names_for(association)
    child_controller = resolve_child_controller(association)
    explicit_attributes = child_controller&.key_attributes.presence || child_controller&.permitted_attributes.presence
    Auto::ModelIntrospection.for(association.klass).child_columns(association, controller_model, attribute_names: explicit_attributes)
  end

  def nested_new_path_for(resource, association)
    polymorphic_url([:new, resource, association.klass.model_name.singular_route_key.to_sym])
  rescue ActionController::UrlGenerationError, NoMethodError
    nil
  end

  def nested_index_path_for(resource, association)
    polymorphic_path([resource, association.klass], request.query_parameters)
  rescue ActionController::UrlGenerationError, NoMethodError
    nil
  end

  # The URL a JSON body carries for a record: the controller's own show route for its
  # own model (record_path_for's reasoning — a custom-named or nested controller links
  # through itself), the registered auto-controller route for any other record, nil
  # when nothing routes there.
  def record_url_for(record)
    if record.is_a?(controller_model)
      url_for(action: :show, id: record, only_path: false)
    else
      # A subclass is served by the controller its base registered.
      klass = AutoController.controller_for_model(record.class) || AutoController.controller_for_model(record.class.base_class)
      klass ? url_for(controller: "/#{klass.controller_path}", action: :show, id: record, only_path: false) : polymorphic_url(record)
    end
  rescue ActionController::UrlGenerationError, NoMethodError
    nil
  end

  # A collection's URL only where a nested controller draws it; a link to nowhere is
  # worse than none, so the caller leaves the key out on nil.
  def nested_index_url_for(resource, association)
    polymorphic_url([resource, association.klass])
  rescue ActionController::UrlGenerationError, NoMethodError
    nil
  end

  # The record partial a JSON template renders: the app's people/_person.json.jbuilder
  # when it wrote one — the same place custom_item_partial_for looks for the HTML row —
  # else the gem's derived shape.
  def record_partial_for(record)
    candidate = custom_item_partial_for(record.class)
    lookup_context.exists?(candidate, [], true) ? candidate : "auto/record"
  end

  # The frame around a whole collection, search bar included. A record's tab loads
  # its nested index into it.
  def collection_frame_id_for(model)
    "auto-collection-#{model.model_name.route_key}"
  end

  # The frame a search redraws: the rows and the pagination, never the search bar.
  def collection_rows_frame_id_for(model)
    "auto-collection-#{model.model_name.route_key}-rows"
  end

  def collection_count_id_for(model)
    "auto-collection-#{model.model_name.route_key}-count"
  end

  def collection_partial_for(association)
    # element, not singular, so this matches custom_item_partial_for and Rails'
    # to_partial_path. They agree for a non-namespaced model (singular == element) but
    # diverge for a namespaced one, e.g. Product::Document -> product/documents/document.
    "#{association.klass.model_name.collection}/#{association.klass.model_name.element}"
  end

  def custom_item_partial_for(model)
    prefix = if controller.class.scoped_views && model == controller_model
      controller.controller_path
    else
      model.model_name.collection
    end
    "#{prefix}/#{model.model_name.element}"
  end

  private

  def breadcrumb_base
    crumbs = [["Home", auto_home_path]]
    crumbs << [breadcrumb_label(parent_record), polymorphic_path(parent_record)] if parent_record
    crumbs
  end

  def resolve_child_controller(association)
    parent_ns = controller_model.name.pluralize
    child_name = association.klass.name.demodulize.pluralize
    candidate = "#{parent_ns}::#{child_name}Controller".safe_constantize ||
                "#{association.klass.name.pluralize}Controller".safe_constantize

    # Only an AutoController exposes key_attributes/permit. A same-named plain
    # controller (e.g. the app's auth SessionsController) must not be treated as one.
    candidate if candidate.is_a?(Class) && candidate < AutoController
  end
end
