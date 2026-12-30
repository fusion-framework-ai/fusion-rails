module Auto
  class McpController < ApplicationController
    PROTOCOL_VERSIONS = %w[ 2025-11-25 2025-06-18 2025-03-26 2024-11-05 ].freeze

    skip_after_action :verify_fusion_authorization, raise: false
    # Every MCP message is a POST, which a token that may only read may not send. The
    # auto controller that answers a call asks what the token may send.
    allow_unauthenticated_access
    # Only a token signs a client in here, so there is no session to borrow.
    skip_forgery_protection
    before_action :require_an_access_token

    def create
      message = JSON.parse(request.raw_post)
      # A message with no id is a notification, which gets no answer.
      return head :accepted unless message.is_a?(Hash) && message.key?("id")

      render json: { jsonrpc: "2.0", id: message["id"] }.merge(answer(message["method"], message["params"] || {}))
    rescue JSON::ParserError
      render json: { jsonrpc: "2.0", id: nil, error: { code: -32700, message: "Parse error" } }, status: :bad_request
    end

    # A client asks here for a stream of the server's own messages, and this server sends none.
    def show
      head :method_not_allowed
    end

    private
      def require_an_access_token
        @access_token = find_access_token_by_authorization_header
        return if @access_token

        challenge = [ %(scope="#{Mcp::Action.offered.any?(&:writes?) ? "read write" : "read"}") ]
        # Without it a client does not look for the application's OAuth sign-in.
        challenge << %(resource_metadata="#{oauth_protected_resource_url(path: "mcp")}") if respond_to?(:oauth_protected_resource_url)
        response.headers["WWW-Authenticate"] = "Bearer #{challenge.join(", ")}"
        render json: { error: "Send one of your access tokens as Authorization: Bearer <token>." }, status: :unauthorized
      end

      def answer(method, params)
        case method
        when "initialize" then { result: { protocolVersion: protocol_version(params["protocolVersion"]), capabilities: { tools: {} }, serverInfo: server_info } }
        when "ping" then { result: {} }
        when "tools/list" then { result: { tools: actions } }
        when "tools/call"
          action = actions.find { |offered| offered.name.to_s == params["name"] }
          action ? { result: action.call(params["arguments"] || {}, request.env) } : { error: { code: -32602, message: "Unknown tool: #{params["name"]}" } }
        else { error: { code: -32601, message: "Method not found" } }
        end
      end

      def actions
        @actions ||= Mcp::Action.offered_to(@access_token)
      end

      def protocol_version(asked)
        PROTOCOL_VERSIONS.include?(asked) ? asked : PROTOCOL_VERSIONS.first
      end

      def server_info
        name = (Rails.application.class.module_parent_name || Rails.application.class.name).titleize
        { name: name.parameterize, title: name, version: "1" }
      end
  end
end
