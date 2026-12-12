# The page where a user sees the MCP clients they have signed in, and disconnects one.
# Doorkeeper's controller, with this gem's page in the layout the record pages use.
class Fusion::Agent::Oauth::AuthorizedApplicationsController < Doorkeeper::AuthorizedApplicationsController
  layout "auto"
  # Doorkeeper reads and revokes only the signed-in user's own clients.
  skip_after_action :verify_fusion_authorization, raise: false
end
