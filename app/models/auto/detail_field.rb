module Auto
  class DetailField
    attr_reader :view, :record, :attribute_name, :introspection

    delegate :content_tag, :link_to, to: :view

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
      if (association = introspection.belongs_to_for(attribute_name))
        association_value(association)
      elsif (polymorphic = introspection.polymorphic_for(attribute_name))
        association_value(polymorphic)
      else
        plain_value
      end
    end

    def association_value(association)
      related = record.public_send(association.name)
      if related
        display = related.public_send(ModelIntrospection.display_method(related.class))
        content_tag(:p, link_to(display, related, class: "link"), class: "mt-1 text-sm font-semibold")
      else
        content_tag(:p, "None", class: "mt-1 text-sm text-base-content/50 italic")
      end
    end

    def plain_value
      raw_value = record.public_send(attribute_name)
      column = record.class.columns_hash[attribute_name.to_s]

      if raw_value.present? && record.class.defined_enums.key?(attribute_name.to_s)
        content_tag(:p, class: "mt-1") do
          content_tag(:span, raw_value.to_s.titleize, class: "badge badge-sm badge-info rounded-full")
        end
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
