# Where an MCP client, such as Claude, reaches the application's tools. Not an
# ApplicationController: it reads no session, so there is none to borrow or to require.
class Fusion::Mcp::ServersController < ActionController::API
  include ActionController::HttpAuthentication::Token::ControllerMethods

  before_action :require_a_tool_to_offer
  before_action :authenticate_by_token

  def create = answer

  # A client may ask here for a stream of the server's own messages. This server sends
  # none, and the transport says so.
  def show = answer

  private
    def require_a_tool_to_offer
      head :not_found unless Fusion::Mcp::ToolSet.any?
    end

    # One of the user's access tokens, or the token a client was issued when the user
    # signed it in. Every request here is a POST, so what the token may do is asked of
    # the token and not of the request's method.
    def authenticate_by_token
      if (access_token = user_access_token)
        sign_in access_token.user, may_write: access_token.allows?("POST")
      elsif oauth_token_acceptable?
        sign_in User.find_by(id: doorkeeper_token.resource_owner_id), may_write: doorkeeper_token.includes_scope?(FusionMcp::AuthorizationServer::WRITE)
      end

      challenge unless Current.user
    end

    # Deactivating a user deletes their access tokens and leaves the tokens Doorkeeper
    # keeps, so it is asked here.
    def sign_in(user, may_write:)
      return if user.nil? || user.try(:deactivated?)

      Current.user = user
      @may_write = may_write
    end

    def user_access_token
      authenticate_with_http_token { |token, _options| User::AccessToken.find_by(token: token) }
    end

    # Doorkeeper's own lookup, which also retires the refresh token this one replaced. A
    # token issued for another address, or for none, is not this endpoint's to accept.
    def oauth_token_acceptable?
      doorkeeper_token&.acceptable?(FusionMcp::AuthorizationServer::READ) &&
        doorkeeper_token.resource.to_s.split.include?(fusion_mcp_url)
    end

    # Tells an MCP client where to learn how to sign in, and what to ask for.
    def challenge
      response.headers["WWW-Authenticate"] = MCP::Server::OAuth::Challenge.build(
        error: ("invalid_token" if request.authorization.present?), scope: Fusion::Mcp.scopes.join(" "),
        resource_metadata: fusion_mcp_oauth_resource_metadata_url)
      render json: { error: "Sign in with OAuth, or send one of your access tokens as Authorization: Bearer <token>." },
        status: :unauthorized
    end

    def answer
      status, headers, body = Fusion::Mcp::Server.new(request, may_write: @may_write).answer
      response.headers.merge!(headers)
      render body: body.join, status: status
    end
end
