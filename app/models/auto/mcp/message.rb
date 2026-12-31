module Auto
  module Mcp
    class Message
      PROTOCOL_VERSION = "2026-07-28".freeze
      PROTOCOL_VERSION_META_KEY = "io.modelcontextprotocol/protocolVersion".freeze
      HTTP_STATUSES = { -32600 => :bad_request, -32020 => :bad_request, -32022 => :bad_request, -32602 => :bad_request, -32601 => :not_found }.freeze
      CACHEABLE_FOR_ANY_USER = { ttlMs: 5.minutes.in_milliseconds, cacheScope: "public" }.freeze

      def self.from_request(request) = new(request.request_parameters, request)

      def initialize(json_rpc_message, client_request)
        @json_rpc_message, @client_request = json_rpc_message, client_request
      end

      def notification? = requested_method.present? && !@json_rpc_message.key?("id")
      def response = @response ||= { jsonrpc: "2.0", id: @json_rpc_message["id"] }.merge(invalid_request || header_error || result_or_error)
      def http_status = response.key?(:error) ? HTTP_STATUSES.fetch(response.dig(:error, :code)) : :ok

      private
        def requested_method = @json_rpc_message["method"]
        def params = @json_rpc_message["params"] || {}
        def meta = params["_meta"].is_a?(Hash) ? params["_meta"] : {}
        def header(name) = @client_request.headers[name]

        def invalid_request
          { error: { code: -32600, message: "Invalid Request" } } unless requested_method.is_a?(String) && params.is_a?(Hash)
        end

        def header_error
          version_in_header = header("MCP-Protocol-Version")

          if version_in_header.blank?
            header_mismatch "This server needs the MCP-Protocol-Version header.", supported: [ PROTOCOL_VERSION ]
          elsif version_in_header != PROTOCOL_VERSION
            { error: { code: -32022, message: "Unsupported protocol version", data: { supported: [ PROTOCOL_VERSION ], requested: version_in_header } } }
          elsif meta[PROTOCOL_VERSION_META_KEY] != version_in_header
            header_mismatch "The MCP-Protocol-Version header does not match the protocol version in _meta."
          elsif header("Mcp-Method") != requested_method
            header_mismatch "The Mcp-Method header does not match the method in the body."
          elsif requested_method == "tools/call" && header("Mcp-Name") != params["name"]
            header_mismatch "The Mcp-Name header does not match the name in the body."
          end
        end

        def header_mismatch(message, **data) = { error: { code: -32020, message: message, data: data.presence }.compact }

        def result_or_error
          case requested_method
          when "server/discover" then complete_result(supportedVersions: [ PROTOCOL_VERSION ], capabilities: { tools: {} }, _meta: { "io.modelcontextprotocol/serverInfo" => server_info }, **CACHEABLE_FOR_ANY_USER)
          when "tools/list" then complete_result(tools: Action.offered, **CACHEABLE_FOR_ANY_USER)
          when "tools/call" then action_result
          else { error: { code: -32601, message: "Method not found" } }
          end
        end

        def action_result
          action = Action.offered.find { |offered_action| offered_action.name.to_s == params["name"] }
          arguments = params["arguments"] || {}

          if action.nil?
            { error: { code: -32602, message: "Unknown tool: #{params["name"]}" } }
          elsif arguments.is_a?(Hash)
            complete_result(**action.call(arguments, @client_request))
          else
            { error: { code: -32602, message: "The arguments of #{action.name} must be an object." } }
          end
        end

        def complete_result(**result) = { result: { resultType: "complete", **result } }

        def server_info
          application_name = (Rails.application.class.module_parent_name || Rails.application.class.name).titleize
          { name: application_name.parameterize, title: application_name, version: "1" }
        end
    end
  end
end
