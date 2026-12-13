# The document an MCP client reads to learn who signs users in for one agent's endpoint.
class Fusion::Agent::Oauth::ResourceMetadataController < ActionController::API
  def show
    if (agent = Fusion::Agent::Base.offered_over_mcp_named(params[:agent]))
      render json: MCP::Server::OAuth::ProtectedResourceMetadata.new(resource: fusion_agent_mcp_url(agent.mcp_name),
        authorization_servers: [ request.base_url ], scopes_supported: [ FusionAgent::AuthorizationServer::SCOPE ])
    else
      head :not_found
    end
  end
end
