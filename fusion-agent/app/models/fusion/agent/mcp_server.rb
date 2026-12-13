# One agent's record tools, offered to an MCP client such as Claude for one request, and
# run as the user who signed the client in. The official SDK (the mcp gem) speaks the
# protocol; this says which tools there are.
class Fusion::Agent::McpServer
  # A tool here finds, shows, or returns a link to a form. None changes a record.
  ANNOTATIONS = { read_only_hint: true, destructive_hint: false, open_world_hint: false }.freeze

  INSTRUCTIONS = "Find and read the application's records as the user who signed in, " \
    "and draft new records and changes for that user to save."

  # The name a client and its user know the server by, such as "Invoicing Assistant".
  def self.title(agent_class)
    application = Rails.application.class.module_parent_name || Rails.application.class.name
    "#{application.titleize} #{agent_class.mcp_title}"
  end

  def initialize(engager, agent_class, base_url:)
    @engager = engager
    @agent_class = agent_class
    @base_url = base_url
  end

  def answer(request)
    transport.handle_request(request)
  end

  private
    # Stateless and answered whole: a controller builds this for each request. The Host
    # and Origin checks are off because only the request's token is trusted, not its source.
    def transport
      MCP::Server::Transports::StreamableHTTPTransport.new(server,
        stateless: true, enable_json_response: true, serve_subscriptions_listen: false,
        dns_rebinding_protection: false)
    end

    def server
      title = self.class.title(@agent_class)
      MCP::Server.new(name: title.parameterize, title: title,
        version: FusionAgent::VERSION, tools: tools, capabilities: { tools: {} }, instructions: instructions,
        configuration: MCP::Configuration.new(exception_reporter: method(:report)))
    end

    def instructions
      if (description = @agent_class.mcp_description)
        "#{description.delete_suffix(".")}. #{INSTRUCTIONS}"
      else
        INSTRUCTIONS
      end
    end

    # A tool is a method of the engager. One that only another record provides would
    # fail when called, so an agent that grants one is refused before a client sees it.
    def tools
      @agent_class.record_tools_for(@engager).map do |tool|
        if @engager.respond_to?(tool.name)
          mcp_tool(tool)
        else
          raise ArgumentError, "#{@agent_class.name} offers #{tool.name} over MCP, " \
            "which #{@engager.class.name} does not provide"
        end
      end
    end

    def mcp_tool(tool)
      engager, base_url = @engager, @base_url
      description = tool.class.description_outside_conversation || tool.description

      # The SDK passes its context to a block that takes any keyword, and a tool takes none of it.
      MCP::Tool.define(name: tool.name, description: description,
        input_schema: tool.parameters_schema, annotations: ANNOTATIONS) do |server_context: nil, **arguments|
        result = engager.with_agent_tool_links(base_url) { tool.execute(**arguments) }
        MCP::Tool::Response.new([ { type: "text", text: result.to_json } ],
          error: result.is_a?(Hash) && result.key?(:error))
      end
    end

    def report(error, context)
      Rails.error.report(error, handled: true, context: { mcp: context.to_s.truncate(500) })
    end
end
