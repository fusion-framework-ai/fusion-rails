module Auto
  module Mcp
    class Message
      PROTOCOL_VERSION = "2026-07-28".freeze
      PROTOCOL_VERSION_META_KEY = "io.modelcontextprotocol/protocolVersion".freeze
      HTTP_STATUS_OF_ERROR_CODE = { -32020 => :bad_request, -32022 => :bad_request, -32602 => :bad_request, -32601 => :not_found }.freeze
      PARSE_ERROR = { jsonrpc: "2.0", id: nil, error: { code: -32700, message: "Parse error" } }.freeze
      # The list of actions changes only when the application is deployed, and is the same for every user.
      CACHING = { ttlMs: 5.minutes.in_milliseconds, cacheScope: "public" }.freeze

      def self.from_request(request) = new(JSON.parse(request.raw_post), request.env)

      def initialize(json_rpc_message, client_request_env)
        @json_rpc_message, @client_request_env = json_rpc_message, client_request_env
      end

      def notification?
        !(@json_rpc_message.is_a?(Hash) && @json_rpc_message.key?("id"))
      end

      def response
        @response ||= { jsonrpc: "2.0", id: @json_rpc_message["id"] }.merge(header_error || result_or_error)
      end

      def http_status
        response.key?(:error) ? HTTP_STATUS_OF_ERROR_CODE.fetch(response.dig(:error, :code)) : :ok
      end

      private
        def requested_method = @json_rpc_message["method"]
        def params = @json_rpc_message["params"] || {}
        def header(name) = @client_request_env["HTTP_#{name.upcase.tr("-", "_")}"]

        def header_error
          version_in_header = header("MCP-Protocol-Version")

          if version_in_header.blank?
            header_mismatch "This server needs the MCP-Protocol-Version header.", supported: [ PROTOCOL_VERSION ]
          elsif version_in_header != PROTOCOL_VERSION
            { error: { code: -32022, message: "Unsupported protocol version", data: { supported: [ PROTOCOL_VERSION ], requested: version_in_header } } }
          elsif params.dig("_meta", PROTOCOL_VERSION_META_KEY) != version_in_header
            header_mismatch "The MCP-Protocol-Version header does not match the protocol version in _meta."
          elsif header("Mcp-Method") != requested_method
            header_mismatch "The Mcp-Method header does not match the method in the body."
          elsif requested_method == "tools/call" && header("Mcp-Name") != params["name"]
            header_mismatch "The Mcp-Name header does not match the name in the body."
          end
        end

        def header_mismatch(message, **data)
          { error: { code: -32020, message: message, data: data.presence }.compact }
        end

        def result_or_error
          case requested_method
          when "server/discover" then complete_result(supportedVersions: [ PROTOCOL_VERSION ], capabilities: { tools: {} }, _meta: { "io.modelcontextprotocol/serverInfo" => server_info }, **CACHING)
          when "tools/list" then complete_result(tools: Action.offered, **CACHING)
          when "tools/call" then result_of_calling_the_action
          else { error: { code: -32601, message: "Method not found" } }
          end
        end

        def result_of_calling_the_action
          action = Action.offered.find { |offered_action| offered_action.name.to_s == params["name"] }
          return { error: { code: -32602, message: "Unknown tool: #{params["name"]}" } } unless action

          complete_result(**action.call(params["arguments"] || {}, @client_request_env))
        end

        def complete_result(**result) = { result: { resultType: "complete", **result } }

        def server_info
          application_name = (Rails.application.class.module_parent_name || Rails.application.class.name).titleize
          { name: application_name.parameterize, title: application_name, version: "1" }
        end
    end
  end
end
