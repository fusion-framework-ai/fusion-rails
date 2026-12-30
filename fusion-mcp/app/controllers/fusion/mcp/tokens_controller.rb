# Where an MCP client exchanges the code its user's browser brought back for one of that
# user's access tokens. The client signs in with the token as any client of the API does.
class Fusion::Mcp::TokensController < ActionController::API
  def create
    grant = Fusion::Mcp::SignInCode.redeem(params[:code].to_s, client_id: params[:client_id], redirect_uri: params[:redirect_uri], code_verifier: params[:code_verifier]) if params[:grant_type] == "authorization_code"
    user = User.find_by(id: grant.user_id) if grant
    return render(json: { error: "invalid_grant" }, status: :bad_request) if user.nil? || user.try(:deactivated?)

    token = user.access_tokens.create!(name: grant.client_name, permission: grant.write ? :write : :read)
    response.headers["Cache-Control"] = "no-store"
    render json: { access_token: token.token, token_type: "Bearer", scope: grant.write ? "read write" : "read" }
  end
end
