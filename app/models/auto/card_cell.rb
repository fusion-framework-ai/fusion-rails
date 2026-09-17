module Auto
  class CardCell
    attr_reader :view, :record, :attribute_name, :introspection

    delegate :content_tag, :link_to, :truncate, :auto_record_path, :badge, :status_color, :render_as_badge?, :viewed, :restricted?, to: :view

    def initialize(view, record, attribute_name)
      @view = view
      @record = view.viewed(record)
      @attribute_name = attribute_name
      @introspection = ModelIntrospection.for(record.class)
    end

    def render
      if (association = introspection.belongs_to_for(attribute_name))
        related = record.public_send(association.name)
        if restricted?(related)
          restricted_span(related)
        else
          related ? related.public_send(ModelIntrospection.display_method(association.klass)) : muted_dash
        end
      elsif (polymorphic = introspection.polymorphic_for(attribute_name))
        related = record.public_send(polymorphic.name)
        if restricted?(related)
          restricted_span(related)
        elsif related
          display = related.public_send(ModelIntrospection.display_method(related.class))
          path = auto_record_path(related)
          path ? link_to(display, path, class: "link", onclick: "event.stopPropagation()") : display
        else
          muted_dash
        end
      elsif restricted?(value)
        restricted_span(value)
      elsif value.present? && render_as_badge?(record.class, attribute_name)
        badge(value.to_s.titleize, color: status_color(record.class, value))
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

    def restricted_span(sentinel)
      content_tag(:span, sentinel.to_s, class: "text-base-content/50 italic")
    end

    def muted_dash
      content_tag(:span, "—", class: "text-base-content/50")
    end

  end
end
