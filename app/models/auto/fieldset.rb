module Auto
  class Fieldset
    attr_reader :form, :attribute, :model

    def initialize(form, attribute, model:)
      @form = form
      @attribute = attribute
      @model = model
    end

    def label
      model.human_attribute_name(attribute)
    end

    def input
      if attachment
        # form_with reads multipart off the builder after the block has run, so a file
        # field is all it takes to make the form carry bytes.
        form.file_field attribute, class: "file-input w-full"
      elsif (enum_mapping = model.defined_enums[attribute.to_s])
        options = enum_mapping.invert
        include_blank = column&.null != false
        form.select attribute, options, { include_blank: include_blank }, class: "select w-full"
      elsif attribute.to_s == model.inheritance_column
        # No blank: a type is chosen at birth, so the first descendant stands in
        # until the person picks — a blank would submit an untyped base row.
        form.select attribute, ModelIntrospection.for(model).type_choices, {}, class: "select w-full"
      else
        case column&.type
        when :text then form.text_area attribute, rows: 8, class: "textarea w-full"
        when :boolean then form.check_box attribute, class: "checkbox checkbox-primary"
        when :integer, :float, :decimal then form.number_field attribute, class: "input w-full"
        when :date then form.date_field attribute, class: "input w-full"
        when :datetime then form.datetime_local_field attribute, class: "input w-full"
        else form.text_field attribute, class: "input w-full"
        end
      end
    end

    private

    def column
      model.columns_hash[attribute.to_s]
    end

    def attachment
      ModelIntrospection.for(model).attachment_for(attribute)
    end
  end
end
