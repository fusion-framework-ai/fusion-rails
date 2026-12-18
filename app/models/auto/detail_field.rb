module Auto
  class DetailField
    attr_reader :view, :record, :attribute_name, :introspection

    delegate :content_tag, :link_to, :badge, :badge_label, :status_color, :render_as_badge?, :url_for, :auto_record_path, :restricted?, :record_or_restricted, to: :view

    def initialize(view, record, attribute_name)
      @view = view
      @record = record
      @attribute_name = attribute_name
      @introspection = ModelIntrospection.for(record.class)
    end

    def render
      content_tag(:div, header + value)
    end

    private

    def header
      content_tag(:h2, introspection.column_header(attribute_name), class: "text-xs font-normal text-base-content/60 uppercase tracking-wide")
    end

    def value
      if introspection.attachment_for(attribute_name)
        attachment_value
      elsif (association = introspection.belongs_to_for(attribute_name))
        association_value(association)
      elsif (polymorphic = introspection.polymorphic_for(attribute_name))
        association_value(polymorphic)
      else
        plain_value
      end
    end

    # An attachment reads as what it is: the file, by name, to download. Without this it
    # would fall through to plain_value, which would print the attachment object itself.
    # The link is the browser's to follow, not Turbo's, as in a row (Auto::TableCell).
    def attachment_value
      attached = record.public_send(attribute_name)
      if attached.attached?
        content_tag(:p, link_to(attached.filename.to_s, url_for(attached), class: "link", data: { turbo: false }), class: "mt-1 text-sm font-semibold")
      else
        content_tag(:p, "—", class: "mt-1 text-sm text-base-content/50")
      end
    end

    def association_value(association)
      related = record_or_restricted(record.public_send(association.name))
      return restricted_value(related) if restricted?(related)

      if related
        display = related.public_send(ModelIntrospection.display_method(related.class))
        path = auto_record_path(related)
        content_tag(:p, path ? link_to(display, path, class: "link") : display, class: "mt-1 text-sm font-semibold")
      else
        content_tag(:p, "None", class: "mt-1 text-sm text-base-content/50 italic")
      end
    end

    def restricted_value(sentinel)
      content_tag(:p, sentinel.to_s, class: "mt-1 text-sm text-base-content/50 italic")
    end

    def plain_value
      raw_value = record.public_send(attribute_name)
      column = record.class.columns_hash[attribute_name.to_s]

      if restricted?(raw_value)
        restricted_value(raw_value)
      elsif raw_value.present? && render_as_badge?(record.class, attribute_name)
        content_tag(:p, badge(badge_label(raw_value), color: status_color(record.class, raw_value)), class: "mt-1")
      elsif [ true, false ].include?(raw_value)
        content_tag(:p, raw_value ? "Yes" : "No", class: "mt-1 text-sm font-semibold")
      elsif raw_value.present? && column&.type == :text
        content_tag(:div, raw_value, class: "mt-1 text-sm whitespace-pre-wrap")
      elsif raw_value.present?
        content_tag(:p, raw_value, class: "mt-1 text-sm font-semibold")
      else
        content_tag(:p, "—", class: "mt-1 text-sm text-base-content/50")
      end
    end

  end
end
