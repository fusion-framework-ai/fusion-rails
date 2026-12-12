# The document an MCP client reads to learn who signs users in for the MCP endpoint.
class Fusion::Agent::Oauth::ResourceMetadataController < ActionController::API
  def show
    render json: MCP::Server::OAuth::ProtectedResourceMetadata.new(resource: fusion_agent_mcp_url,
      authorization_servers: [ request.base_url ], scopes_supported: [ FusionAgent::AuthorizationServer::SCOPE ])
  end
end
