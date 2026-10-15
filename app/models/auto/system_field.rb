module Auto
  # The columns every record carries and no form offers: its id and the two
  # timestamps. They are not the record's own attributes, so the details never
  # list them — they sit apart, in the System Information panel at the foot of the
  # details, rendered as a definition list.
  class SystemField
    ATTRIBUTES = %i[id created_at updated_at].freeze
    UUID = /\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/
    TIMESTAMP = "%b %d, %Y at %H:%M".freeze

    attr_reader :view, :record, :attribute_name

    delegate :content_tag, :icon, to: :view

    # The system attributes a model actually has. A table without timestamps shows
    # only its id; a view without any has nothing to fold away.
    def self.attributes_for(model)
      ATTRIBUTES.select { |attribute| model.column_names.include?(attribute.to_s) }
    end

    def initialize(view, record, attribute_name)
      @view = view
      @record = record
      @attribute_name = attribute_name
    end

    def render
      content_tag(:div, header + value, class: "space-y-1")
    end

    private

    def header
      content_tag(:dt, label, class: "text-sm text-base-content/60")
    end

    def label
      attribute_name == :id ? "ID" : record.class.human_attribute_name(attribute_name)
    end

    def value
      content_tag(:dd, formatted, class: "font-medium")
    end

    def formatted
      raw = record.public_send(attribute_name)

      if raw.nil?
        content_tag(:span, "—", class: "text-base-content/40")
      elsif attribute_name == :id
        identifier(raw.to_s)
      elsif raw.respond_to?(:strftime)
        content_tag(:span, raw.strftime(TIMESTAMP))
      else
        content_tag(:span, raw.to_s)
      end
    end

    # A UUID is long enough to hide most of: eight characters place it on the page
    # and a button copies the whole. An integer is short enough to show in full.
    def identifier(id)
      return content_tag(:span, id, class: "font-mono text-sm") unless id.match?(UUID)

      truncated = content_tag(:span, "#{id[0, 8]}...", class: "text-base-content/70")
      copy = content_tag(:button, icon("clipboard-document", size: :xs),
        type: "button", class: "btn btn-ghost btn-xs", title: "Copy full ID",
        "data-controller": "clipboard", "data-clipboard-text-value": id, "data-action": "clipboard#copy")

      content_tag(:span, truncated + copy, class: "font-mono text-sm inline-flex items-center gap-1")
    end
  end
end
