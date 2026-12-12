# An engager's record tools, offered to an MCP client such as Claude for one request.
# The official SDK (the mcp gem) speaks the protocol; this says which tools there are.
class Fusion::Agent::McpServer
  # A tool here finds, shows, or returns a link to a form. None changes a record.
  ANNOTATIONS = { read_only_hint: true, destructive_hint: false, open_world_hint: false }.freeze

  def initialize(engager, base_url:)
    @engager = engager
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
      application = Rails.application.class.module_parent_name || Rails.application.class.name
      MCP::Server.new(name: application.underscore.dasherize, title: application.titleize,
        version: FusionAgent::VERSION, tools: tools, capabilities: { tools: {} },
        instructions: "Find and read #{application.titleize}'s records as the user whose access " \
          "token signed in, and draft new records and changes for that user to save.",
        configuration: MCP::Configuration.new(exception_reporter: method(:report)))
    end

    def tools
      @engager.conversation_agent_class.record_tools_for(@engager).map { |tool| mcp_tool(tool) }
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
