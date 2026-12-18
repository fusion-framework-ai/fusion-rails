module Auto
  class CardCell
    attr_reader :view, :record, :attribute_name, :introspection

    delegate :content_tag, :link_to, :truncate, :auto_record_path, :badge, :badge_label, :status_color, :render_as_badge?, :url_for, :restricted?, :record_or_restricted, to: :view

    def initialize(view, record, attribute_name)
      @view = view
      @record = record
      @attribute_name = attribute_name
      @introspection = ModelIntrospection.for(record.class)
    end

    def render
      if introspection.attachment_for(attribute_name)
        attachment_cell
      elsif (association = introspection.belongs_to_for(attribute_name))
        related = record_or_restricted(record.public_send(association.name))
        if restricted?(related)
          restricted_span(related)
        else
          related ? related.public_send(ModelIntrospection.display_method(association.klass)) : muted_dash
        end
      elsif (polymorphic = introspection.polymorphic_for(attribute_name))
        related = record_or_restricted(record.public_send(polymorphic.name))
        if restricted?(related)
          restricted_span(related)
        elsif related
          display = related.public_send(ModelIntrospection.display_method(related.class))
          path = auto_record_path(related)
          # The cards sit in a Turbo frame, as the rows do (Auto::TableCell).
          path ? link_to(display, path, class: "link", data: { turbo_frame: "_top" }) : display
        else
          muted_dash
        end
      elsif restricted?(value)
        restricted_span(value)
      elsif value.present? && render_as_badge?(record.class, attribute_name)
        badge(badge_label(value), color: status_color(record.class, value))
      elsif [ true, false ].include?(value)
        value ? "Yes" : "No"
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

    # The card itself is a link (auto/components/_card), and it ignores a click on a
    # link inside it, so the download opens the file rather than the record. The link is
    # the browser's to follow, not Turbo's, as in a row (Auto::TableCell).
    def attachment_cell
      return muted_dash unless value.attached?

      link_to(value.filename.to_s, url_for(value), class: "link", data: { turbo: false })
    end

    def restricted_span(sentinel)
      content_tag(:span, sentinel.to_s, class: "text-base-content/50 italic")
    end

    def muted_dash
      content_tag(:span, "—", class: "text-base-content/50")
    end

  end
end
