module AutoHelper
  def controller_model
    controller.model
  end

  def key_attributes
    controller.class.key_attributes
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
    ignored = controller.class.ignore_has_many.map(&:to_sym)
    controller_model.reflect_on_all_associations(:has_many).reject { |a| ignored.include?(a.name) }
  end

  def tabs_required?
    has_many_associations.any? || key_info_provided? || field_groups_provided?
  end

  def auto_field(form, attribute)
    Auto::Fieldset.new(form, attribute, model: controller_model).render
  end

  def form_attributes_for(model, permitted_attributes)
    Auto::ModelIntrospection.for(model).form_attributes(permitted_attributes)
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

  def card(title, url: nil, &block)
    render partial: "auto/card", locals: { title: title, url: url, body: block ? capture(&block) : nil }
  end

  def detail_field(record, attribute_name)
    Auto::DetailField.new(self, record, attribute_name).render
  end

  def inline_new_url_for(klass)
    url_for(controller: "/#{klass.name.pluralize.underscore}", action: :new, inline: 1)
  rescue ActionController::UrlGenerationError
    nil
  end

  def index_breadcrumbs
    breadcrumb_base + [[controller_model.model_name.human.pluralize, nil]]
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

  def new_breadcrumbs
    collection_label = controller_model.model_name.human.pluralize
    breadcrumb_base + [
      [collection_label, url_for(action: :index)],
      ["New", nil]
    ]
  end

  def breadcrumb_label(record)
    if record.respond_to?(:name) && record.name.present?
      record.name
    else
      "#{record.class.model_name.human} #{record.id}"
    end
  end

  def pages_to_show(current_page, total_pages)
    return (1..total_pages).to_a if total_pages <= 7

    window_start = [ current_page - 2, 2 ].max
    window_end = [ current_page + 2, total_pages - 1 ].min

    pages = [ 1 ]
    pages << :ellipsis if window_start > 2
    (window_start..window_end).each { |p| pages << p }
    pages << :ellipsis if window_end < total_pages - 1
    pages << total_pages
    pages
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
    args = parent ? [parent, record] : record
    polymorphic_path(args)
  rescue ActionController::UrlGenerationError, NoMethodError
    nil
  end

  def display_method_for(klass)
    Auto::ModelIntrospection.display_method(klass)
  end

  def child_attribute_names_for(association)
    child_controller = resolve_child_controller(association)
    explicit_attributes = child_controller&.key_attributes.presence || child_controller&.permit.presence
    Auto::ModelIntrospection.for(association.klass).child_columns(association, controller_model, attribute_names: explicit_attributes)
  end

  def nested_new_path_for(resource, association)
    polymorphic_url([:new, resource, association.klass.model_name.singular.to_sym])
  rescue ActionController::UrlGenerationError, NoMethodError
    nil
  end

  def collection_partial_for(association)
    "#{association.klass.model_name.collection}/#{association.klass.model_name.singular}"
  end

  private

  def breadcrumb_base
    crumbs = [["Home", root_path]]
    crumbs << [breadcrumb_label(parent_record), polymorphic_path(parent_record)] if parent_record
    crumbs
  end

  def resolve_child_controller(association)
    parent_ns = controller_model.name.pluralize
    child_name = association.klass.name.demodulize.pluralize
    "#{parent_ns}::#{child_name}Controller".safe_constantize ||
      "#{association.klass.name.pluralize}Controller".safe_constantize
  end
end
