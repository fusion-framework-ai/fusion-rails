# What one tool takes and what it says it does, read from the auto controller: the
# attributes its form permits, typed from the model's columns.
class Fusion::Mcp::InputSchema
  COLUMN_TYPES = {
    integer: { type: "integer" }, float: { type: "number" }, decimal: { type: "number" },
    boolean: { type: "boolean" }, date: { type: "string", format: "date" },
    datetime: { type: "string", format: "date-time" }
  }.freeze

  def initialize(controller, action, parent_param:, finders:)
    @controller = controller
    @action = action
    @parent_param = parent_param
    @finders = finders
    @model = controller.model
  end

  def to_h
    properties = parent_property.merge(send(:"#{@action}_properties"))
    required = [ @parent_param, (:id if @action.in?(%i[ show update destroy ])) ].compact.map(&:to_s)

    { type: "object", properties: properties, required: required, additionalProperties: false }
  end

  def description
    case @action
    when :index
      "Find #{plural} by any part of their details. Leave query out to list them all, #{@controller.per_page} to a page."
    when :show then "Show one #{singular}, with a URL for each of its collections."
    when :create then "Create #{a_singular}. Returns the saved #{singular}, or the errors that stopped it."
    when :update then "Change #{a_singular}. Send only the attributes being changed."
    when :destroy then "Delete #{a_singular}. This cannot be undone."
    end
  end

  private
    def singular = (@controller.display_name || @model.model_name.human).downcase
    def plural = singular.pluralize
    def a_singular = "#{singular.match?(/\A[aeiou]/) ? "an" : "a"} #{singular}"

    def parent_property
      return {} unless @parent_param

      parent = @controller.parent_model
      { @parent_param => id_of(parent, "The id of the #{parent.model_name.human.downcase} the #{singular} belongs to") }
    end

    def index_properties
      enums = @model.defined_enums.to_h do |name, values|
        [ name.to_sym, { type: "string", enum: values.keys, description: "Only #{plural} with this #{name.humanize.downcase}." } ]
      end

      { query: { type: "string", description: "Text to match, such as all or part of a name." },
        page: { type: "integer", minimum: 1, description: "The page of results. A result names the next page when there is one." } }.merge(enums)
    end

    def show_properties = { id: id_of(@model, "The id of the #{singular}") }
    def destroy_properties = show_properties
    def create_properties = type_property.merge(attribute_properties)
    def update_properties = show_properties.merge(attribute_properties)

    # A model with subclasses is given its class when it is created, and keeps it.
    def type_property
      choices = Auto::ModelIntrospection.for(@model).type_choices
      choices.any? ? { @model.inheritance_column.to_sym => { type: "string", enum: choices.map(&:last) } } : {}
    end

    def attribute_properties
      @controller.permitted_attributes.to_h { |attribute| [ attribute.to_sym, property_for(attribute.to_s) ] }
    end

    def property_for(attribute)
      if (values = @model.defined_enums[attribute])
        { type: "string", enum: values.keys }
      elsif @model.reflect_on_aggregation(attribute.to_sym)
        { type: "string", description: %(An amount with its currency, such as "USD 250".) }
      elsif (association = @model.reflect_on_all_associations(:belongs_to).find { |a| a.foreign_key.to_s == attribute })
        association.polymorphic? ? column_property(attribute) : id_of(association.klass, "The id of the #{association.name.to_s.humanize.downcase}")
      else
        column_property(attribute)
      end
    end

    # A method the form permits has no column, and takes any value.
    def column_property(attribute)
      column = @model.columns_hash[attribute]
      column ? COLUMN_TYPES.fetch(column.type, { type: "string" }) : {}
    end

    def id_of(model, description)
      finder = @finders[model]
      type = model.columns_hash[model.primary_key]&.type == :integer ? "integer" : "string"

      { type: type, description: finder ? "#{description}, from #{finder}." : "#{description}." }
    end
end
