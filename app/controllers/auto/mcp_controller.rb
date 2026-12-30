module Auto
  class McpController < ApplicationController
    skip_after_action :verify_fusion_authorization, raise: false
    before_action :forbid_dns_rebinding

    def create
      message = Mcp::Message.from_request(request)

      if message.notification?
        head :accepted
      else
        render json: message.response, status: message.http_status
      end
    rescue JSON::ParserError
      render json: Mcp::Message::PARSE_ERROR, status: :bad_request
    end

    # A client of an earlier MCP revision opens a stream with GET, which this server does not offer.
    def show = head :method_not_allowed

    private
      def forbid_dns_rebinding
        head :forbidden if request.origin.present? && request.origin != request.base_url
      end
  end
end
