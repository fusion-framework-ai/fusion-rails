# The page where a signed-in user lets an MCP client use one agent's record tools.
# Doorkeeper's controller, with this gem's pages in the application's sign-in layout.
class Fusion::Agent::Oauth::AuthorizationsController < Doorkeeper::AuthorizationsController
  include FusionPolicy::Authorizable

  layout "auth"
  # An access token signs a JSON request in. Answered here, a leaked token would become
  # a sign-in that outlives it.
  before_action { head :not_acceptable if request.format.symbol.in?(%i[ json jsonapi ]) }
  before_action :require_one_agents_endpoint_named
  # Asked before Doorkeeper reads the client, which fetches its document and stores it.
  before_action { authorize! @agent, action: :offered_over_mcp_to, user: current_resource_owner }
  helper_method :return_host

  private
    # The browser's own request says truly where the application is. A client's request
    # says whatever its forwarded host claims, so a token for another address is never issued.
    def require_one_agents_endpoint_named
      @agent = Fusion::Agent::Base.offered_over_mcp.find do |agent|
        Array.wrap(params[:resource]) == [ fusion_agent_mcp_url(agent.mcp_name) ]
      end
      render_error_response Doorkeeper::OAuth::ErrorResponse.new(name: :invalid_target) unless @agent
    end

    def return_host
      URI.parse(pre_auth.redirect_uri).host
    end
end
