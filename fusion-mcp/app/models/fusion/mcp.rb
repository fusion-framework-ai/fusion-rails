# Offers the models that declare `has_auto_controller mcp:` to an MCP client, such as
# Claude, at one endpoint.
module Fusion::Mcp
  # Called from the host's routes file.
  def self.draw_routes(router)
    router.instance_exec do
      # JSON whatever the client's Accept header says, so a refusal is JSON too.
      scope format: false, defaults: { format: :json } do
        post "mcp", to: "fusion/mcp/servers#create", as: :fusion_mcp
        # A client may ask here for a stream of the server's own messages.
        get "mcp", to: "fusion/mcp/servers#show"
      end

      # Where an MCP client signs a user in. Drawn at the root, where a client looks for
      # the documents that describe it, and there only while a model offers a tool.
      constraints ->(_request) { Fusion::Mcp::ToolSet.any? } do
        # A proof, behind a switch until a real client has signed in through it: the
        # sign-in ends in one of the user's access tokens, with no Doorkeeper.
        if ENV["FUSION_MCP_SIGN_IN"] == "access_token"
          get ".well-known/oauth-authorization-server", to: "fusion/mcp/sign_in_metadata#show", format: false, defaults: { format: :json }
          resource :fusion_mcp_connection, path: "mcp/connection", controller: "fusion/mcp/connections", only: %i[ new create destroy ]
          post "mcp/token", to: "fusion/mcp/tokens#create", as: :fusion_mcp_token, format: false, defaults: { format: :json }
        else
          use_doorkeeper do
            controllers authorizations: "fusion/mcp/oauth/authorizations",
              authorized_applications: "fusion/mcp/oauth/authorized_applications"
            skip_controllers :applications, :token_info
          end
        end
        get ".well-known/oauth-protected-resource/mcp", to: "fusion/mcp/oauth/resource_metadata#show",
          as: :fusion_mcp_oauth_resource_metadata, format: false, defaults: { format: :json }
      end
    end
  end

  # What a client asks a user for: to read, and to write when a model offers a tool that does.
  def self.scopes
    [ FusionMcp::AuthorizationServer::READ, (FusionMcp::AuthorizationServer::WRITE if Fusion::Mcp::ToolSet.writes?) ].compact
  end

  # The name a client and its user know the server by, such as "Invoicing".
  def self.title
    (Rails.application.class.module_parent_name || Rails.application.class.name).titleize
  end
end
