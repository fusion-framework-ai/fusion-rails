module Auto
  class TableCell
    attr_reader :view, :record, :attribute_name, :introspection

    delegate :content_tag, :link_to, :truncate, :auto_record_path, :badge, :badge_label, :status_color, :render_as_badge?, :url_for, :restricted?, :record_or_restricted, to: :view

    def initialize(view, record, attribute_name, first_column: false)
      @view = view
      @record = record
      @attribute_name = attribute_name
      @first_column = first_column
      @introspection = ModelIntrospection.for(record.class)
    end

    # The first column is the row's header cell; what goes in it is decided the
    # same way as any other column, so a foreign key there names the record and
    # a badge there is a badge.
    def render
      if introspection.attachment_for(attribute_name)
        attachment_cell
      elsif restricted?(value)
        restricted_cell(value)
      elsif (association = introspection.belongs_to_for(attribute_name))
        association_cell(association)
      elsif (polymorphic = introspection.polymorphic_for(attribute_name))
        polymorphic_cell(polymorphic)
      elsif value.present? && render_as_badge?(record.class, attribute_name)
        cell(badge(badge_label(value), color: status_color(record.class, value)))
      elsif [ true, false ].include?(value)
        cell(value ? "Yes" : "No")
      elsif value.present?
        cell(first_column? ? value : truncate(value.to_s, length: 100))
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
      related = record_or_restricted(record.public_send(association.name))
      return restricted_cell(related) if restricted?(related)

      if related
        cell(related.public_send(ModelIntrospection.display_method(association.klass)))
      else
        empty_cell
      end
    end

    def polymorphic_cell(polymorphic)
      related = record_or_restricted(record.public_send(polymorphic.name))
      return restricted_cell(related) if restricted?(related)
      return empty_cell unless related

      display = related.public_send(ModelIntrospection.display_method(related.class))
      path = auto_record_path(related)
      # The rows sit in a Turbo frame, and Turbo loads a link inside a frame into that
      # frame, where a record's page shows "Content missing". So the link names the page.
      cell(path ? link_to(display, path, class: "link", data: { turbo_frame: "_top" }) : display)
    end

    # The row itself is a link (auto/_table), and it ignores a click on a link inside
    # it, so the download opens the file rather than the record. Turbo takes a link to
    # a file whose name has no extension for a page, and would load it into the rows'
    # frame, so the link is the browser's to follow.
    def attachment_cell
      return empty_cell unless value.attached?

      content_tag(:td, link_to(value.filename.to_s, url_for(value), class: "link", data: { turbo: false }))
    end

    def restricted_cell(sentinel)
      content_tag(first_column? ? :th : :td, sentinel.to_s, class: "text-base-content/50 italic")
    end

    def empty_cell
      cell("—", muted: true)
    end

    def cell(content, muted: false)
      if first_column?
        content_tag(:th, content, class: muted ? "text-base-content/50" : "font-medium")
      else
        content_tag(:td, content, class: ("text-base-content/50" if muted))
      end
    end

  end
end
