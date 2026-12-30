module Auto
  module Mcp
    class Message
      PROTOCOL_VERSIONS = %w[ 2025-11-25 2025-06-18 2025-03-26 2024-11-05 ].freeze
      PARSE_ERROR = { jsonrpc: "2.0", id: nil, error: { code: -32700, message: "Parse error" } }.freeze

      def initialize(json_rpc_message, client_request_env)
        @json_rpc_message, @client_request_env = json_rpc_message, client_request_env
      end

      def notification?
        !(@json_rpc_message.is_a?(Hash) && @json_rpc_message.key?("id"))
      end

      def response
        { jsonrpc: "2.0", id: @json_rpc_message["id"] }.merge(result_or_error)
      end

      private
        def params = @json_rpc_message["params"] || {}

        def result_or_error
          case @json_rpc_message["method"]
          when "initialize" then { result: { protocolVersion: agreed_protocol_version, capabilities: { tools: {} }, serverInfo: server_info } }
          when "ping" then { result: {} }
          when "tools/list" then { result: { tools: Action.offered } }
          when "tools/call" then result_of_calling_the_action
          else { error: { code: -32601, message: "Method not found" } }
          end
        end

        def result_of_calling_the_action
          action = Action.offered.find { |offered_action| offered_action.name.to_s == params["name"] }
          return { error: { code: -32602, message: "Unknown tool: #{params["name"]}" } } unless action

          { result: action.call(params["arguments"] || {}, @client_request_env) }
        end

        def agreed_protocol_version
          PROTOCOL_VERSIONS.include?(params["protocolVersion"]) ? params["protocolVersion"] : PROTOCOL_VERSIONS.first
        end

        def server_info
          application_name = (Rails.application.class.module_parent_name || Rails.application.class.name).titleize
          { name: application_name.parameterize, title: application_name, version: "1" }
        end
    end
  end
end
