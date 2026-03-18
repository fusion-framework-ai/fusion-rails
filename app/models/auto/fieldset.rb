module Auto
  class Fieldset
    include ActionView::Helpers::TagHelper

    attr_reader :form, :attribute, :model

    def initialize(form, attribute, model:)
      @form = form
      @attribute = attribute
      @model = model
    end

    def render
      content_tag(:fieldset, class: "fieldset") do
        legend + input
      end
    end

    private

    def legend
      content_tag(:legend, model.human_attribute_name(attribute), class: "text-xs font-normal text-base-content/60 uppercase tracking-wide")
    end

    def column
      model.columns_hash[attribute.to_s]
    end

    def input
      if (enum_mapping = model.defined_enums[attribute.to_s])
        options = enum_mapping.invert
        include_blank = column&.null != false
        form.select attribute, options, { include_blank: include_blank }, class: "select w-full"
      else
        case column&.type
        when :text     then form.text_area attribute, rows: 8, class: "textarea w-full"
        when :boolean  then form.check_box attribute, class: "checkbox checkbox-primary"
        when :integer, :float, :decimal then form.number_field attribute, class: "input w-full"
        when :date     then form.date_field attribute, class: "input w-full"
        when :datetime then form.datetime_local_field attribute, class: "input w-full"
        else form.text_field attribute, class: "input w-full"
        end
      end
    end
  end
end
