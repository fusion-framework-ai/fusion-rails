module Auto
  class McpController < ApplicationController
    PROTOCOL_VERSIONS = %w[ 2025-11-25 2025-06-18 2025-03-26 2024-11-05 ].freeze

    skip_after_action :verify_fusion_authorization, raise: false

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
      # Every MCP message is a POST, which a token that may only read may not send. The
      # auto controller that answers a call asks what the token may send.
      def access_token_allows_request?(access_token) = true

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
        @actions ||= Mcp::Action.offered_to(find_access_token_by_authorization_header)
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
