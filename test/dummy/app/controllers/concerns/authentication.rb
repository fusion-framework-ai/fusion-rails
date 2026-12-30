module Authentication
  extend ActiveSupport::Concern

  included do
    before_action :require_authentication
    helper_method :authenticated?
  end

  class_methods do
    def allow_unauthenticated_access(**options)
      skip_before_action :require_authentication, **options
    end
  end

  private
    def authenticated?
      bearer_request? ? Current.user.present? : resume_session
    end

    def require_authentication
      if bearer_request?
        authenticate_by_bearer_token || request_http_token_authentication
      else
        resume_session || request_authentication
      end
    end

    def resume_session
      Current.session ||= find_session_by_cookie
    end

    def find_session_by_cookie
      Session.find_by(id: cookies.signed[:session_id]) if cookies.signed[:session_id]
    end

    def request_authentication
      return request_http_token_authentication if request.format.symbol.in?(%i[ json jsonapi ])

      session[:return_to_after_authenticating] = request.url
      redirect_to new_session_path
    end

    def after_authentication_url
      session.delete(:return_to_after_authenticating) || root_url
    end

    def start_new_session_for(user)
      user.sessions.create!(user_agent: request.user_agent, ip_address: request.remote_ip).tap do |session|
        Current.session = session
        cookies.signed.permanent[:session_id] = { value: session.id, httponly: true, same_site: :lax }
      end
    end

    def terminate_session
      Current.session.destroy
      cookies.delete(:session_id)
    end

    # A JSON request that carries an Authorization header is a token request, and
    # the cookie beside it is not read: one credential decides, and a token's
    # permission means what it says whatever the browser's session could do.
    def bearer_request?
      request.format.symbol.in?(%i[ json jsonapi ]) && request.authorization.present?
    end

    def authenticate_by_bearer_token
      @authenticated_by_bearer_token ||= find_access_token_by_authorization_header.then do |access_token|
        next unless access_token && access_token_allows_request?(access_token)

        Current.user = access_token.user
        true
      end
    end

    def find_access_token_by_authorization_header
      authenticate_with_http_token { |token, _options| User::AccessToken.find_by(token: token) }
    end

    # A controller whose requests do not say what they do by their method answers for
    # itself, as Auto::McpController does: every MCP message is a POST.
    def access_token_allows_request?(access_token)
      access_token.allows?(request.request_method)
    end

    # An OAuth client learns from this header where to sign a user in (RFC 9728).
    def request_http_token_authentication(*)
      super
      response.headers["WWW-Authenticate"] = %(Bearer resource_metadata="#{oauth_protected_resource_url(path: request.path.delete_prefix("/"))}")
    end

    # Forgery is the borrowing of a session. A token request rode no session, and a
    # JSON request with no session cookie has none to borrow; every other JSON
    # request keeps its authenticity token.
    def verified_request?
      super || (bearer_request? ? authenticate_by_bearer_token.present? : request.format.symbol.in?(%i[ json jsonapi ]) && find_session_by_cookie.nil?)
    end

    # A token request that failed the forgery check failed for want of a valid
    # token: 401, not the forgery exception.
    def handle_unverified_request
      bearer_request? ? request_http_token_authentication : super
    end
end
