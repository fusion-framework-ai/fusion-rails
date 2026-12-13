# The page where a user sees the MCP clients they have signed in, and disconnects one.
# Doorkeeper's controller, with this gem's page in the layout the record pages use.
class Fusion::Agent::Oauth::AuthorizedApplicationsController < Doorkeeper::AuthorizedApplicationsController
  layout "auto"
  # Doorkeeper reads and revokes only the signed-in user's own clients.
  skip_after_action :verify_fusion_authorization, raise: false
  # The page is HTML, for a person at a browser, and not for a client an access token signs in.
  before_action { head :not_acceptable if request.format.symbol.in?(%i[ json jsonapi ]) }

  def index
    @agents = Fusion::Agent::Base.offered_over_mcp_to(current_resource_owner)
    @agent_titles = agent_titles_by_application
    super
  end

  private
    # Disconnecting a client takes it from every agent, so the page names them.
    def agent_titles_by_application
      titles = Fusion::Agent::Base.offered_over_mcp.to_h { |agent| [ fusion_agent_mcp_url(agent.mcp_name), agent.mcp_title ] }
      tokens = Doorkeeper.config.access_token_model.active_for(current_resource_owner)

      tokens.pluck(:application_id, :resource).each_with_object(Hash.new { |hash, id| hash[id] = [] }) do |(application_id, resource), connected|
        connected[application_id] |= titles.values_at(*resource.to_s.split).compact
      end
    end
end
