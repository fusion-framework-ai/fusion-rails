module Auto
  class McpController < ApplicationController
    skip_after_action :verify_fusion_authorization, raise: false
    before_action :forbid_dns_rebinding

    rescue_from ActionDispatch::Http::Parameters::ParseError do
      render json: { jsonrpc: "2.0", id: nil, error: { code: -32700, message: "Parse error" } }, status: :bad_request
    end

    def create
      message = Mcp::Message.from_request(request)

      if message.notification?
        head :accepted
      else
        render json: message.response, status: message.http_status
      end
    end

    # A client of an earlier MCP revision opens a stream with GET, which this server does not offer.
    def show = head :method_not_allowed

    private
      def forbid_dns_rebinding
        head :forbidden if request.origin.present? && request.origin != request.base_url
      end
  end
end
