# Where an MCP client, such as Claude, reaches a user's record tools. Not an
# ApplicationController: it reads no session, so there is none to borrow or to require.
class Fusion::Agent::McpController < ActionController::API
  include ActionController::HttpAuthentication::Token::ControllerMethods
  include FusionPolicy::Authorizable

  before_action :require_tools_offered
  before_action :authenticate_by_access_token

  def create = answer

  # A client may ask here for a stream of the server's own messages. This server sends
  # none, and the transport says so.
  def show = answer

  private
    def require_tools_offered
      head :not_found unless Fusion::Agent.offer_tools_over_mcp
    end

    # A token with either permission: every request to this endpoint is a POST, and no
    # tool changes a record.
    def authenticate_by_access_token
      access_token = authenticate_with_http_token { |token, _options| User::AccessToken.find_by(token: token) }

      if access_token
        Current.user = access_token.user
      else
        response.headers["WWW-Authenticate"] = %(Bearer realm="Application")
        render json: { error: "Send one of your access tokens as Authorization: Bearer <token>." }, status: :unauthorized
      end
    end

    # The tools are those of the user's own assistant, so whoever may not talk to it in
    # the application may not use them from outside it.
    def answer
      authorize! Current.user, action: :conversation_editable_by

      status, headers, body = Fusion::Agent::McpServer.new(Current.user, base_url: request.base_url).answer(request)
      response.headers.merge!(headers)
      render body: body.join, status: status
    end
end
