# The application's tools, offered to an MCP client such as Claude for one request. The
# official SDK (the mcp gem) speaks the protocol; this says which tools there are.
class Fusion::Mcp::Server
  INSTRUCTIONS = "Work with the application's records as the user who signed in. " \
    "Each tool reaches only what that user may see and change."

  # may_write: whether the client's token lets it create, change and delete.
  def initialize(request, may_write:)
    @request = request
    @may_write = may_write
  end

  def answer
    transport.handle_request(@request)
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
      title = Fusion::Mcp.title
      MCP::Server.new(name: title.parameterize, title: title,
        version: FusionMcp::VERSION, tools: tools, capabilities: { tools: {} }, instructions: INSTRUCTIONS,
        configuration: MCP::Configuration.new(exception_reporter: method(:report)))
    end

    # A client that may only read is not shown a tool that writes.
    def tools
      Fusion::Mcp::ToolSet.tools.select { |tool| @may_write || !tool.write? }.map { |tool| mcp_tool(tool) }
    end

    def mcp_tool(tool)
      request = @request

      # The SDK passes its context to a block that takes any keyword, and a tool takes none of it.
      MCP::Tool.define(name: tool.name, description: tool.description,
        input_schema: tool.input_schema, annotations: tool.annotations) do |server_context: nil, **arguments|
        result = Fusion::Mcp::ToolCall.new(tool, arguments, request: request).result
        MCP::Tool::Response.new([ { type: "text", text: result.body.to_json } ], error: result.error?)
      end
    end

    def report(error, context)
      Rails.error.report(error, handled: true, context: { mcp: context.to_s.truncate(500) })
    end
end
