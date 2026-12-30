# The document an MCP client reads to learn who signs users in for the application's endpoint.
class Fusion::Mcp::Oauth::ResourceMetadataController < ActionController::API
  def show
    render json: MCP::Server::OAuth::ProtectedResourceMetadata.new(resource: fusion_mcp_url,
      authorization_servers: [ request.base_url ], scopes_supported: Fusion::Mcp.scopes)
  end
end
