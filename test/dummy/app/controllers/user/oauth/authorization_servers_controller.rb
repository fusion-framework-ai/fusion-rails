# RFC 8414 fixes the document's keys.
class User::Oauth::AuthorizationServersController < ApplicationController
  skip_after_action :verify_fusion_authorization, raise: false
  allow_unauthenticated_access

  def show
    render json: { issuer: request.base_url, authorization_endpoint: new_user_oauth_url, token_endpoint: user_oauth_access_token_url,
      response_types_supported: %w[ code ], grant_types_supported: %w[ authorization_code ], code_challenge_methods_supported: %w[ S256 ],
      token_endpoint_auth_methods_supported: %w[ none ], scopes_supported: %w[ read write ], client_id_metadata_document_supported: true }
  end
end
