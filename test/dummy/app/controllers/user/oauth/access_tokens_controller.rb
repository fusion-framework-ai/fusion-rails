class User::Oauth::AccessTokensController < ActionController::API
  before_action { render json: { error: "unsupported_grant_type" }, status: :bad_request unless params[:grant_type] == "authorization_code" }

  def create
    access_token = User::AccessToken.from_oauth(**oauth_params)

    if access_token.present?
      response.headers["Cache-Control"] = "no-store"
      render json: { access_token: access_token.token, token_type: "Bearer" }
    else
      render json: { error: "invalid_grant" }, status: :bad_request
    end
  end

  private
    def oauth_params = params.permit(:code, :client_id, :redirect_uri, :code_verifier).to_h.symbolize_keys
end
