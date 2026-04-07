module Auto
  class CardCell
    attr_reader :view, :record, :attribute_name, :introspection

    delegate :content_tag, :link_to, :truncate, :polymorphic_path, to: :view

    def initialize(view, record, attribute_name)
      @view = view
      @record = record
      @attribute_name = attribute_name
      @introspection = ModelIntrospection.for(record.class)
    end

    def render
      if (association = introspection.belongs_to_for(attribute_name))
        related = record.public_send(association.name)
        related ? related.public_send(ModelIntrospection.display_method(association.klass)) : muted_dash
      elsif (polymorphic = introspection.polymorphic_for(attribute_name))
        related = record.public_send(polymorphic.name)
        if related
          display = related.public_send(ModelIntrospection.display_method(related.class))
          link_to(display, polymorphic_path(related), class: "link", onclick: "event.stopPropagation()")
        else
          muted_dash
        end
      elsif value.present? && record.class.defined_enums.key?(attribute_name.to_s)
        content_tag(:span, value.to_s.titleize, class: "badge badge-sm badge-info rounded-full")
      elsif value.present?
        truncate(value.to_s, length: 100)
      else
        muted_dash
      end
    end

    private

    def value
      @value ||= record.public_send(attribute_name)
    end

    def muted_dash
      content_tag(:span, "—", class: "text-base-content/50")
    end
  end
end
