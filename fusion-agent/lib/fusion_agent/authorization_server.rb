# frozen_string_literal: true

module FusionAgent
  # Doorkeeper as the OAuth authorization server an MCP client signs a user in through.
  # The gem configures it, so no application's copy of these settings can fall behind.
  module AuthorizationServer
    # The one scope. No tool changes a record, so there is nothing more to grant.
    SCOPE = "read"

    LOOPBACK_HOSTS = %w[ localhost 127.0.0.1 ::1 ].freeze

    def self.configure
      Doorkeeper.configure do
        orm :active_record

        # The application's own controller, so its sign-in guards the consent page.
        base_controller "ApplicationController"
        # Halts when nobody is signed in: a block that answers nil would let the action run.
        resource_owner_authenticator { Current.user || head(:unauthorized) }

        # A client is public and names itself by the URL of its metadata document, as MCP
        # prefers, so there is no registration endpoint for a stranger to fill.
        client_authentication :none
        use_client_id_metadata_documents scopes: [ SCOPE ]
        default_scopes SCOPE

        grant_flows %w[ authorization_code ]
        force_pkce
        pkce_code_challenge_methods %w[ S256 ]
        use_refresh_token
        hash_token_secrets
        access_token_expires_in 1.hour
        access_token_methods :from_bearer_authorization
        allow_token_introspection false

        resource_indicator_validator ->(resources, _client) { resources.all? { |resource| FusionAgent::AuthorizationServer.mcp_endpoint?(resource) } }
        # A desktop client, such as Claude Code, receives its code on the user's own machine.
        force_ssl_in_redirect_uri { |uri| LOOPBACK_HOSTS.exclude?(uri.hostname) }
      end
    end

    # The path only: this has no request to read the host from. The consent page checks the
    # whole address, and a later request may only narrow what was consented to.
    def self.mcp_endpoint?(resource)
      path = URI.parse(resource).path
      Fusion::Agent::Base.offered_over_mcp.any? do |agent|
        path == Rails.application.routes.url_helpers.fusion_agent_mcp_path(agent.mcp_name)
      end
    rescue URI::InvalidURIError
      false
    end
  end
end
