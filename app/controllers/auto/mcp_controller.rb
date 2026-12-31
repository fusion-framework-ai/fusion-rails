module Auto
  class McpController < ApiController
    allow_unauthenticated_access only: :show
    before_action :forbid_dns_rebinding, except: :show

    rescue_from ActionDispatch::Http::Parameters::ParseError do
      render json: { jsonrpc: "2.0", id: nil, error: { code: -32700, message: "Parse error" } }, status: :bad_request
    end

    # A client of an earlier MCP revision opens a stream with GET, which this server does not offer.
    def index = head :method_not_allowed

    # A client reads two documents to find where to sign a user in. They share no key, so one answers at both addresses.
    def show
      render json: protected_resource_metadata.merge(authorization_server_metadata)
    end

    def create
      message = Mcp::Message.from_request(request)

      if message.notification?
        head :accepted
      else
        render json: message.response, status: message.http_status
      end
    end

    private
      def forbid_dns_rebinding
        head :forbidden if request.origin.present? && request.origin != request.base_url
      end

      # A client that is given only the address of /mcp starts the OAuth sign-in from resource_metadata (RFC 9728).
      # Rails' own header has none, so that client could not sign a user in.
      def request_http_token_authentication(*)
        super
        response.headers["WWW-Authenticate"] = %(Bearer resource_metadata="#{oauth_protected_resource_url}")
      end

      def protected_resource_metadata
        {
          resource: mcp_url,
          authorization_servers: [ request.base_url ],
          bearer_methods_supported: %w[ header ]
        }
      end

      def authorization_server_metadata
        {
          issuer: request.base_url,
          authorization_endpoint: new_user_oauth_url,
          token_endpoint: user_oauth_access_token_url,
          response_types_supported: %w[ code ],
          grant_types_supported: %w[ authorization_code ],
          code_challenge_methods_supported: %w[ S256 ],
          token_endpoint_auth_methods_supported: %w[ none ],
          client_id_metadata_document_supported: true,
          authorization_response_iss_parameter_supported: true
        }
      end
  end
end
