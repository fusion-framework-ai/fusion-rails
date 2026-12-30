# The parameters and the answer are those of OAuth's token request (RFC 6749 section 4.1.3), which a client sends unasked.
class User::Oauth::AccessTokensController < ApplicationController
  skip_after_action :verify_fusion_authorization, raise: false
  allow_unauthenticated_access
  # The client has no session to forge.
  skip_forgery_protection

  def create
    if params[:grant_type] == "authorization_code"
      access_token = User::Oauth.swap(code: params[:code], client_id: params[:client_id], redirect_uri: params[:redirect_uri], code_verifier: params[:code_verifier])
    end
    return render(json: { error: "invalid_grant" }, status: :bad_request) unless access_token

    response.headers["Cache-Control"] = "no-store"
    render json: { access_token: access_token.token, token_type: "Bearer", scope: access_token.permission_write? ? "read write" : "read" }
  end
end
