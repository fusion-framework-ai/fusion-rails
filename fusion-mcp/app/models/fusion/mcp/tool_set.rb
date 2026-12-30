# The tools the application offers an MCP client: one for each action that a routed auto
# controller names in `mcp:`. Read from the routes, so a tool exists only where a JSON
# request to the same action would be routed.
class Fusion::Mcp::ToolSet
  VERBS = { index: "GET", show: "GET", create: "POST", update: "PATCH", destroy: "DELETE" }.freeze
  PREFIXES = { index: "find", show: "show", create: "create", update: "update", destroy: "destroy" }.freeze

  Tool = Data.define(:name, :description, :input_schema, :controller, :action, :parent_param) do
    def verb = VERBS.fetch(action)
    def write? = verb != "GET"
    def model = controller.model

    # What a client is told about the tool before its user allows a call.
    def annotations
      { read_only_hint: !write?, destructive_hint: action.in?(%i[ update destroy ]), idempotent_hint: action != :create, open_world_hint: false }
    end
  end

  class << self
    def tools = @tools ||= new.tools
    def any? = tools.any?
    def writes? = tools.any?(&:write?)
    def reset = @tools = nil
  end

  def tools
    offered = offers
    finders = offered.select { |offer| offer[:action] == :index && offer[:parent_param].nil? }
      .to_h { |offer| [ offer[:controller].model, name_for(offer) ] }

    offered.map { |offer| tool_for(offer, finders) }.tap { |tools| refuse_a_name_used_twice(tools) }
  end

  private
    def offers
      Rails.application.try(:reload_routes_unless_loaded)

      Rails.application.routes.routes.filter_map do |route|
        controller = controller_named(route.defaults[:controller])
        action = route.defaults[:action]&.to_sym
        next unless controller&.mcp_actions&.include?(action) && route.verb == VERBS[action]

        { controller: controller, action: action, parent_param: (route.required_parts - [ :id ]).first }
      end.uniq
    end

    def controller_named(path)
      controller = "#{path}_controller".camelize.safe_constantize if path
      controller if controller.is_a?(Class) && controller < AutoController
    end

    # find_invoices and show_invoice for InvoicesController, and find_invoice_line_items
    # for the line items nested under an invoice.
    def name_for(offer)
      controller = offer[:controller]
      resource = if controller.parent_model
        "#{controller.parent_model.model_name.singular}_#{controller.controller_name}"
      else
        controller.controller_path.tr("/", "_")
      end

      "#{PREFIXES.fetch(offer[:action])}_#{offer[:action] == :index ? resource : resource.singularize}"
    end

    def tool_for(offer, finders)
      controller, action, parent_param = offer.values_at(:controller, :action, :parent_param)
      schema = Fusion::Mcp::InputSchema.new(controller, action, parent_param: parent_param, finders: finders)

      Tool.new(name: name_for(offer), description: schema.description, input_schema: schema.to_h,
        controller: controller, action: action, parent_param: parent_param)
    end

    def refuse_a_name_used_twice(tools)
      tools.group_by(&:name).each do |name, same|
        next if same.one?

        raise ArgumentError, "#{same.map { |tool| tool.controller.name }.to_sentence} both offer the MCP tool #{name}. " \
          "Give one of them controller_name:."
      end
    end
end
