module Auto
  class TableCell
    attr_reader :view, :record, :attribute_name, :introspection

    delegate :content_tag, :link_to, :truncate, :auto_record_path, :badge, :status_color, :render_as_badge?, :url_for, :viewed, :restricted?, to: :view

    def initialize(view, record, attribute_name, first_column: false)
      @view = view
      @record = view.viewed(record)
      @attribute_name = attribute_name
      @first_column = first_column
      @introspection = ModelIntrospection.for(record.class)
    end

    def render
      if introspection.attachment_for(attribute_name)
        attachment_cell
      elsif restricted?(value)
        restricted_cell(value)
      elsif first_column?
        content_tag(:th, value.present? ? value : "—", class: "font-medium")
      elsif (association = introspection.belongs_to_for(attribute_name))
        association_cell(association)
      elsif (polymorphic = introspection.polymorphic_for(attribute_name))
        polymorphic_cell(polymorphic)
      elsif value.present? && render_as_badge?(record.class, attribute_name)
        content_tag(:td, badge(value.to_s.titleize, color: status_color(record.class, value)))
      elsif value.present?
        content_tag(:td, truncate(value.to_s, length: 100))
      else
        empty_cell
      end
    end

    private

    def first_column? = @first_column

    def value
      @value ||= record.public_send(attribute_name)
    end

    def association_cell(association)
      related = record.public_send(association.name)
      return restricted_cell(related) if restricted?(related)

      if related
        content_tag(:td, related.public_send(ModelIntrospection.display_method(association.klass)))
      else
        empty_cell
      end
    end

    def polymorphic_cell(polymorphic)
      related = record.public_send(polymorphic.name)
      return restricted_cell(related) if restricted?(related)
      return empty_cell unless related

      display = related.public_send(ModelIntrospection.display_method(related.class))
      path = auto_record_path(related)
      cell = path ? link_to(display, path, class: "link", onclick: "event.stopPropagation()") : display
      content_tag(:td, cell)
    end

    # The row itself is a link (auto/_table), so the download stops the click from
    # travelling on and navigating somewhere else instead.
    def attachment_cell
      return empty_cell unless value.attached?

      content_tag(:td, link_to(value.filename.to_s, url_for(value), class: "link",
        onclick: "event.stopPropagation()"))
    end

    def restricted_cell(sentinel)
      content_tag(first_column? ? :th : :td, sentinel.to_s, class: "text-base-content/50 italic")
    end

    def empty_cell
      content_tag(:td, "—", class: "text-base-content/50")
    end

  end
end
