# Where an MCP client, such as Claude, reaches one agent's record tools. Not an
# ApplicationController: it reads no session, so there is none to borrow or to require.
class Fusion::Agent::McpController < ActionController::API
  include ActionController::HttpAuthentication::Token::ControllerMethods
  include FusionPolicy::Authorizable

  before_action :require_an_agent_that_offers_its_tools
  before_action :authenticate_by_token

  def create = answer

  # A client may ask here for a stream of the server's own messages. This server sends
  # none, and the transport says so.
  def show = answer

  private
    def require_an_agent_that_offers_its_tools
      @agent = Fusion::Agent::Base.offered_over_mcp_named(params[:agent])
      head :not_found unless @agent
    end

    # One of the user's access tokens, or the token a client was issued when the user
    # signed it in. Either reads: every request here is a POST, and no tool changes a record.
    def authenticate_by_token
      if (user = access_token_user || oauth_token_user)
        Current.user = user
      else
        challenge
      end
    end

    def access_token_user
      authenticate_with_http_token { |token, _options| User::AccessToken.find_by(token: token) }&.user
    end

    # Doorkeeper's own lookup, which also retires the refresh token this one replaced.
    # Deactivating a user deletes their access tokens and leaves these, so it is asked here.
    def oauth_token_user
      if doorkeeper_token&.acceptable?(FusionAgent::AuthorizationServer::SCOPE) && issued_for_this_endpoint?
        User.find_by(id: doorkeeper_token.resource_owner_id).then { |user| user unless user.try(:deactivated?) }
      end
    end

    # A token issued for another agent's address, or for none, is not this endpoint's to accept.
    def issued_for_this_endpoint?
      doorkeeper_token.resource.to_s.split.include?(fusion_agent_mcp_url(@agent.mcp_name))
    end

    # Tells an MCP client where to learn how to sign in.
    def challenge
      response.headers["WWW-Authenticate"] = MCP::Server::OAuth::Challenge.build(
        error: ("invalid_token" if request.authorization.present?), scope: FusionAgent::AuthorizationServer::SCOPE,
        resource_metadata: fusion_agent_oauth_resource_metadata_url(@agent.mcp_name))
      render json: { error: "Sign in with OAuth, or send one of your access tokens as Authorization: Bearer <token>." },
        status: :unauthorized
    end

    def answer
      authorize! @agent, action: :offered_over_mcp_to

      status, headers, body = Fusion::Agent::McpServer.new(Current.user, @agent, base_url: request.base_url).answer(request)
      response.headers.merge!(headers)
      render body: body.join, status: status
    end
end
