# frozen_string_literal: true

require "dummy_helper"

# An OAuth client signs a user in and ends with one of the user's access tokens. The
# pages are the generator's, as the dummy carries them (the generator test holds the
# two copies equal).
class UserOauthTest < ActionDispatch::IntegrationTest
  CLAUDE = "https://claude.example/oauth/client-metadata"
  CALLBACK = "https://claude.example/callback"
  VERIFIER = "a-code-verifier-of-at-least-forty-three-characters"

  setup do
    https!
    @user = sign_up
    # No test fetches a client's document.
    documents = { CLAUDE => { "client_id" => CLAUDE, "client_name" => "Claude", "redirect_uris" => [ CALLBACK, "http://localhost/callback" ] } }
    @fetch = User::Oauth.method(:client_document)
    User::Oauth.define_singleton_method(:client_document) { |client_id| documents[client_id] }
  end

  teardown { User::Oauth.define_singleton_method(:client_document, @fetch) }

  test "a client signs a user in, and ends with one of the user's access tokens" do
    # The client calls the MCP endpoint with no token, and is told where to learn how to sign in.
    post mcp_path, params: { jsonrpc: "2.0", id: 1, method: "tools/list" }.to_json, headers: { "Content-Type" => "application/json" }
    assert_response :unauthorized
    get response.headers["WWW-Authenticate"][/resource_metadata="([^"]+)"/, 1]
    assert_equal({ "resource" => "https://www.example.com/mcp", "authorization_servers" => [ "https://www.example.com" ],
      "scopes_supported" => %w[ read write ], "bearer_methods_supported" => %w[ header ] }, response.parsed_body)

    get "/.well-known/oauth-authorization-server"
    server = response.parsed_body
    assert_equal "https://www.example.com/user/oauth/new", server["authorization_endpoint"]
    assert_equal "https://www.example.com/user/oauth/token", server["token_endpoint"]
    assert_equal %w[ S256 ], server["code_challenge_methods_supported"]
    assert server["client_id_metadata_document_supported"]

    # The client sends the user's browser to the Connect page. A visitor signs in first.
    get server["authorization_endpoint"], params: request_from_the_client
    assert_redirected_to new_session_path

    sign_in
    get server["authorization_endpoint"], params: request_from_the_client
    assert_response :ok
    assert_select "h1", "Connect Claude?"
    assert_includes response.body, "It can create and change the records you can"
    assert_includes response.body, "claude.example"

    # The user clicks Connect, and the browser carries a code back to the client.
    assert_difference -> { @user.oauths.count }, 1 do
      post user_oauth_path, params: request_from_the_client
    end
    back = URI.parse(response.location)
    answer = URI.decode_www_form(back.query).to_h
    assert_equal [ "claude.example", "/callback", "xyz" ], [ back.host, back.path, answer["state"] ]

    # The client swaps the code for an access token, which signs it in as the API's clients are.
    reset!
    https!
    assert_difference -> { @user.access_tokens.count }, 1 do
      post server["token_endpoint"], params: swap(answer["code"])
    end
    assert_response :ok
    assert_equal "no-store", response.headers["Cache-Control"]
    token = response.parsed_body
    assert_equal [ "Bearer", "read write" ], token.values_at("token_type", "scope")

    access_token = @user.access_tokens.find_by!(token: token["access_token"])
    assert_equal [ "Claude", "write" ], [ access_token.name, access_token.permission ]
    assert_equal access_token, @user.oauths.sole.access_token

    post mcp_path, params: { jsonrpc: "2.0", id: 1, method: "tools/list" }.to_json,
      headers: { "Content-Type" => "application/json", "Authorization" => "Bearer #{token["access_token"]}" }
    assert_equal %w[ index show create update destroy ], response.parsed_body.dig("result", "tools").pluck("name")
  end

  test "a code works once, only with the client's proof, only for that client and return address, and only for five minutes" do
    sign_in

    assert_no_difference "User::AccessToken.count" do
      [ { code_verifier: "another-verifier" }, { client_id: "https://other.example/client" }, { redirect_uri: "https://other.example/callback" } ].each do |wrong|
        post token_user_oauth_path, params: swap(connect).merge(wrong)
        assert_response :bad_request
        assert_equal({ "error" => "invalid_grant" }, response.parsed_body)
      end

      code = connect
      travel 6.minutes do
        post token_user_oauth_path, params: swap(code)
        assert_response :bad_request
      end
    end

    code = connect
    post token_user_oauth_path, params: swap(code)
    assert_response :ok
    assert_no_difference "User::AccessToken.count" do
      post token_user_oauth_path, params: swap(code)
      assert_response :bad_request
    end
  end

  test "a client that asks only to read gets a token that only reads" do
    sign_in
    get new_user_oauth_path, params: request_from_the_client(scope: "read")
    assert_includes response.body, "It cannot create, change or delete a record."

    post token_user_oauth_path, params: swap(connect(scope: "read"))
    assert_equal "read", response.parsed_body["scope"]
    assert @user.access_tokens.sole.permission_read?
  end

  test "a user who cancels sends the client back with nothing" do
    sign_in

    assert_no_difference "User::Oauth.count" do
      delete user_oauth_path, params: request_from_the_client
    end
    assert_equal({ "error" => "access_denied", "state" => "xyz" }, URI.decode_www_form(URI.parse(response.location).query).to_h)
  end

  test "a client nobody can read, or a return address it does not list, is refused on a page and sent nowhere" do
    sign_in

    get new_user_oauth_path, params: request_from_the_client(client_id: "https://unknown.example/client")
    assert_response :bad_request
    assert_includes response.body, "Client is not a client this application can read."

    assert_no_difference "User::Oauth.count" do
      post user_oauth_path, params: request_from_the_client(redirect_uri: "https://evil.example/callback")
    end
    assert_response :bad_request
    assert_includes response.body, "Redirect uri is not an address Claude may be sent back to."
  end

  test "a client on the user's own machine is sent back to whichever port it listens on" do
    sign_in

    post user_oauth_path, params: request_from_the_client(redirect_uri: "http://localhost:53124/callback")
    assert_equal [ "localhost", 53124 ], URI.parse(response.location).then { |back| [ back.host, back.port ] }
  end

  test "a request with no code challenge, or for another application, sends the client back with the error" do
    sign_in

    { { code_challenge: "" } => "invalid_request", { code_challenge_method: "plain" } => "invalid_request",
      { resource: "https://other.example/mcp" } => "invalid_target" }.each do |wrong, error|
      assert_no_difference "User::Oauth.count" do
        post user_oauth_path, params: request_from_the_client(**wrong)
      end
      assert_equal error, URI.decode_www_form(URI.parse(response.location).query).to_h["error"]
    end
  end

  test "the Connect page is not served as JSON, which an access token could sign in for" do
    get new_user_oauth_path, params: request_from_the_client, headers: bearer(@user, permission: :write), as: :json

    assert_response :not_acceptable
  end

  test "the record of the sign-in goes with its token, however the token is deleted" do
    sign_in
    post token_user_oauth_path, params: swap(connect)

    assert_difference "User::Oauth.count", -1 do
      @user.access_tokens.delete_all
    end
  end

  private
    def sign_in
      post session_path, params: { email_address: @user.email_address, password: "a-long-enough-password" }
    end

    def request_from_the_client(**changes)
      { client_id: CLAUDE, redirect_uri: CALLBACK, response_type: "code", state: "xyz", scope: "read write",
        code_challenge: Base64.urlsafe_encode64(Digest::SHA256.digest(VERIFIER), padding: false), code_challenge_method: "S256",
        resource: "https://www.example.com/mcp" }.merge(changes)
    end

    # The code the browser carries back when the user clicks Connect.
    def connect(**changes)
      post user_oauth_path, params: request_from_the_client(**changes)
      URI.decode_www_form(URI.parse(response.location).query).to_h.fetch("code")
    end

    def swap(code)
      { grant_type: "authorization_code", code: code, client_id: CLAUDE, redirect_uri: CALLBACK, code_verifier: VERIFIER }
    end
end
