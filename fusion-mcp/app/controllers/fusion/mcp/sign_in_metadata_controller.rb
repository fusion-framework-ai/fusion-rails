# The document that tells an MCP client where a user signs it in and where it exchanges
# the code for a token (RFC 8414).
class Fusion::Mcp::SignInMetadataController < ActionController::API
  def show
    render json: { issuer: request.base_url, authorization_endpoint: new_fusion_mcp_connection_url, token_endpoint: fusion_mcp_token_url,
      response_types_supported: %w[ code ], grant_types_supported: %w[ authorization_code ], code_challenge_methods_supported: %w[ S256 ],
      token_endpoint_auth_methods_supported: %w[ none ], scopes_supported: Fusion::Mcp.scopes, client_id_metadata_document_supported: true }
  end
end
