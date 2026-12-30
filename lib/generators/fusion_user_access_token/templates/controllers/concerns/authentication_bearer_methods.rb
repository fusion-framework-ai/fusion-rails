
    # A JSON request that carries an Authorization header is a token request, and
    # the cookie beside it is not read: one credential decides, and a token's
    # permission means what it says whatever the browser's session could do.
    def bearer_request?
      request.format.symbol.in?(%i[ json jsonapi ]) && request.authorization.present?
    end

    def authenticate_by_bearer_token
      @authenticated_by_bearer_token ||= find_access_token_by_authorization_header.then do |access_token|
        next unless access_token&.allows?(request.request_method)

        Current.user = access_token.user
        true
      end
    end

    # Auto::McpController needs the token before it knows the method of the call: every MCP message is a POST.
    def find_access_token_by_authorization_header
      authenticate_with_http_token { |token, _options| User::AccessToken.find_by(token: token) }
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
