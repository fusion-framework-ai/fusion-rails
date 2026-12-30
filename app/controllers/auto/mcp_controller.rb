module Auto
  class McpController < ApplicationController
    skip_after_action :verify_fusion_authorization, raise: false

    def create
      message = Mcp::Message.new(JSON.parse(request.raw_post), request.env)

      if message.notification?
        head :accepted
      else
        render json: message.response
      end
    rescue JSON::ParserError
      render json: Mcp::Message::PARSE_ERROR, status: :bad_request
    end

    # A client asks here for a stream of the server's own messages, and this server sends none.
    def show
      head :method_not_allowed
    end
  end
end
