# The page where a signed-in user lets an MCP client use the application's tools.
# Doorkeeper's controller, with this gem's pages in the application's sign-in layout.
class Fusion::Mcp::Oauth::AuthorizationsController < Doorkeeper::AuthorizationsController
  layout "auth"
  # Any signed-in user may connect a client, and each tool asks the model's policy.
  skip_after_action :verify_fusion_authorization, raise: false
  # An access token signs a JSON request in. Answered here, a leaked token would become
  # a sign-in that outlives it.
  before_action { head :not_acceptable if request.format.symbol.in?(%i[ json jsonapi ]) }
  before_action :require_the_endpoint_named
  helper_method :return_host, :asks_to_write?

  private
    # The browser's own request says truly where the application is. A client's request
    # says whatever its forwarded host claims, so a token for another address is never issued.
    def require_the_endpoint_named
      return if Array.wrap(params[:resource]) == [ fusion_mcp_url ]

      render_error_response Doorkeeper::OAuth::ErrorResponse.new(name: :invalid_target)
    end

    def return_host
      URI.parse(pre_auth.redirect_uri).host
    end

    def asks_to_write?
      pre_auth.scopes.include?(FusionMcp::AuthorizationServer::WRITE)
    end
end
