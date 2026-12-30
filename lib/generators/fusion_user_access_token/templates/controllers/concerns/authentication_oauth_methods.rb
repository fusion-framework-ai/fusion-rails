
    # An OAuth client learns from this header where to sign a user in (RFC 9728).
    def request_http_token_authentication(*)
      super
      response.headers["WWW-Authenticate"] = %(Bearer resource_metadata="#{oauth_protected_resource_url(path: request.path.delete_prefix("/"))}")
    end
