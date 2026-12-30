require "test_helper"

class User::OauthsControllerTest < ActionDispatch::IntegrationTest
  CLAUDE = "https://claude.example/oauth/client-metadata"
  CALLBACK = "https://claude.example/callback"
  VERIFIER = "a-code-verifier-of-at-least-forty-three-characters"

  setup do
    # No test fetches a client's metadata.
    User::Oauth::ClientMetadata.alias_method :fetch_metadata_over_https, :fetch_metadata
    User::Oauth::ClientMetadata.define_method(:fetch_metadata) do
      { "client_id" => CLAUDE, "client_name" => "Claude", "redirect_uris" => [ CALLBACK ] } if client_id == CLAUDE
    end
    sign_in_as users(:one)
  end

  teardown { User::Oauth::ClientMetadata.alias_method :fetch_metadata, :fetch_metadata_over_https }

  test "a client the user authorizes exchanges its code for one of the user's access tokens, once" do
    get new_user_oauth_path, params: request_from_the_client
    assert_select "h1", "Authorize Claude"

    post user_oauth_path, params: request_from_the_client
    code = URI.decode_www_form(URI.parse(response.location).query).to_h.fetch("code")

    assert_difference -> { users(:one).access_tokens.count }, 1 do
      post user_oauth_access_token_path, params: token_request_for(code)
    end
    assert_response :ok
    access_token = users(:one).access_tokens.find_by!(token: response.parsed_body["access_token"])
    assert_equal [ "Claude", "write" ], [ access_token.name, access_token.permission ]

    assert_no_difference -> { User::AccessToken.count } do
      post user_oauth_access_token_path, params: token_request_for(code)
    end
    assert_response :bad_request
  end

  test "the record of the sign-in goes with its token, however the token is deleted" do
    post user_oauth_path, params: request_from_the_client
    post user_oauth_access_token_path, params: token_request_for(URI.decode_www_form(URI.parse(response.location).query).to_h.fetch("code"))

    assert_difference -> { User::Oauth.count }, -1 do
      users(:one).access_tokens.delete_all
    end
  end

  test "a code is not exchanged without the client's proof" do
    post user_oauth_path, params: request_from_the_client
    code = URI.decode_www_form(URI.parse(response.location).query).to_h.fetch("code")

    assert_no_difference -> { User::AccessToken.count } do
      post user_oauth_access_token_path, params: token_request_for(code).merge(code_verifier: "another-verifier")
    end
    assert_response :bad_request
  end

  test "a return address the client does not list is refused on a page" do
    post user_oauth_path, params: request_from_the_client.merge(redirect_uri: "https://evil.example/callback")

    assert_response :bad_request
    assert_equal 0, User::Oauth.count
  end

  private
    def request_from_the_client
      { client_id: CLAUDE, redirect_uri: CALLBACK, response_type: "code", state: "xyz", scope: "read write",
        code_challenge: Base64.urlsafe_encode64(Digest::SHA256.digest(VERIFIER), padding: false), code_challenge_method: "S256" }
    end

    def token_request_for(code)
      { grant_type: "authorization_code", code: code, client_id: CLAUDE, redirect_uri: CALLBACK, code_verifier: VERIFIER }
    end
end
