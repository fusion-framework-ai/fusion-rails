# The page where a user sees the MCP clients they have signed in, and disconnects one.
# Doorkeeper's controller, with this gem's page in the layout the record pages use.
class Fusion::Mcp::Oauth::AuthorizedApplicationsController < Doorkeeper::AuthorizedApplicationsController
  layout "auto"
  # Doorkeeper reads and revokes only the signed-in user's own clients.
  skip_after_action :verify_fusion_authorization, raise: false
  # The page is HTML, for a person at a browser, and not for a client an access token signs in.
  before_action { head :not_acceptable if request.format.symbol.in?(%i[ json jsonapi ]) }

  def index
    @writing_applications = writing_application_ids
    super
  end

  private
    # The clients the user let write, so the page says what each can do.
    def writing_application_ids
      tokens = Doorkeeper.config.access_token_model.active_for(current_resource_owner)

      tokens.pluck(:application_id, :scopes).filter_map do |application_id, scopes|
        application_id if scopes.to_s.split.include?(FusionMcp::AuthorizationServer::WRITE)
      end.to_set
    end
end
