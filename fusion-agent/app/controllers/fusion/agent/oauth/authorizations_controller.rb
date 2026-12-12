# The page where a signed-in user lets an MCP client use their record tools.
# Doorkeeper's controller, with this gem's pages in the application's sign-in layout.
class Fusion::Agent::Oauth::AuthorizationsController < Doorkeeper::AuthorizationsController
  layout "auth"
  # Doorkeeper asks whether this user may connect a client, by the gem's own setting.
  skip_after_action :verify_fusion_authorization, raise: false
  helper_method :return_host

  private
    def return_host
      URI.parse(pre_auth.redirect_uri).host
    end
end
