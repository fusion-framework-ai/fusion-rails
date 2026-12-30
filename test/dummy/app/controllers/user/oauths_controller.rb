# Signs an OAuth client, such as Claude, in as the user at the browser. The client sends
# the browser to the Connect page, the user's answer goes back to the client with a code,
# and the client swaps the code for one of the user's access tokens. The request and
# response of each step are OAuth's (RFC 6749, with PKCE), so a client needs no set-up.
class User::OauthsController < ApplicationController
  layout "auth"
  skip_after_action :verify_fusion_authorization, raise: false
  allow_unauthenticated_access only: %i[ token authorization_server protected_resource ]
  # The client that swaps a code has no session to forge.
  skip_forgery_protection only: :token
  # The Connect page is HTML. A token issues nothing, not even another token.
  before_action(only: %i[ new create destroy ]) { head :not_acceptable if request.format.symbol.in?(%i[ json jsonapi ]) }
  before_action :set_oauth, only: %i[ new create destroy ]

  def new
  end

  def create
    @oauth.save!
    send_back code: @oauth.code
  end

  def destroy
    send_back error: "access_denied"
  end

  def token
    if params[:grant_type] == "authorization_code"
      access_token = User::Oauth.swap(code: params[:code], client_id: params[:client_id], redirect_uri: params[:redirect_uri], code_verifier: params[:code_verifier])
    end
    return render(json: { error: "invalid_grant" }, status: :bad_request) unless access_token

    response.headers["Cache-Control"] = "no-store"
    render json: { access_token: access_token.token, token_type: "Bearer", scope: access_token.permission_write? ? "read write" : "read" }
  end

  # Tells a client where to send the user's browser, and where to swap the code (RFC 8414).
  def authorization_server
    render json: { issuer: request.base_url, authorization_endpoint: new_user_oauth_url, token_endpoint: token_user_oauth_url,
      response_types_supported: %w[ code ], grant_types_supported: %w[ authorization_code ], code_challenge_methods_supported: %w[ S256 ],
      token_endpoint_auth_methods_supported: %w[ none ], scopes_supported: %w[ read write ], client_id_metadata_document_supported: true }
  end

  # Tells a client that the access tokens for an address here, such as /mcp, come from
  # this application (RFC 9728).
  def protected_resource
    render json: { resource: [ request.base_url, params[:path] ].compact.join("/"), authorization_servers: [ request.base_url ],
      scopes_supported: %w[ read write ], bearer_methods_supported: %w[ header ] }
  end

  private
    # The client and its return address are checked before the browser is sent anywhere:
    # until they are, the return address is a stranger's word.
    def set_oauth
      @oauth = Current.user.oauths.new(params.permit(:client_id, :redirect_uri, :code_challenge))
      @oauth.permission = :write if params[:scope].to_s.split.include?("write")
      @oauth.validate

      if @oauth.errors.include?(:client_id) || @oauth.errors.include?(:redirect_uri)
        render :error, status: :bad_request
      elsif @oauth.errors.any? || params[:response_type] != "code" || params[:code_challenge_method] != "S256"
        send_back error: "invalid_request"
      elsif params[:resource].present? && !params[:resource].to_s.start_with?(request.base_url)
        send_back error: "invalid_target"
      end
    end

    def send_back(**answer)
      uri = URI.parse(@oauth.redirect_uri)
      uri.query = URI.encode_www_form(URI.decode_www_form(uri.query.to_s) + answer.merge(state: params[:state]).compact.to_a)
      redirect_to uri.to_s, allow_other_host: true
    end
end
