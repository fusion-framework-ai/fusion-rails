# frozen_string_literal: true

require "dummy_helper"

class UserOauthTest < ActionDispatch::IntegrationTest
  CLAUDE = "https://claude.example/oauth/client-metadata"
  NAMELESS = "https://nameless.example/oauth/client-metadata"
  CALLBACK = "https://claude.example/callback"
  VERIFIER = "a-code-verifier-of-at-least-forty-three-characters"

  setup do
    https!
    @user = sign_up
    # A test does not reach the network, so none fetches a client's metadata.
    metadata = { CLAUDE => { "client_id" => CLAUDE, "client_name" => "Claude", "redirect_uris" => [ CALLBACK, "http://localhost/callback", "http://claude.example/callback" ] },
      NAMELESS => { "client_id" => NAMELESS, "redirect_uris" => [ CALLBACK ] } }
    User::Oauth::ClientMetadata.define_singleton_method(:get_json) { |client_id| metadata.fetch(client_id) { raise User::Oauth::ClientMetadata::NotFound } }
  end

  teardown { User::Oauth::ClientMetadata.singleton_class.remove_method(:get_json) }

  test "a client signs a user in, and ends with one of the user's access tokens" do
    post mcp_path, params: { jsonrpc: "2.0", id: 1, method: "tools/list" }.to_json, headers: { "Content-Type" => "application/json" }
    assert_response :unauthorized
    get response.headers["WWW-Authenticate"][/resource_metadata="([^"]+)"/, 1]
    assert_equal [ "https://www.example.com/mcp", [ "https://www.example.com" ], %w[ header ] ],
      response.parsed_body.values_at("resource", "authorization_servers", "bearer_methods_supported")

    get "/.well-known/oauth-authorization-server"
    server = response.parsed_body
    assert_equal "https://www.example.com/user/oauth/new", server["authorization_endpoint"]
    assert_equal "https://www.example.com/user/oauth/access_token", server["token_endpoint"]
    assert_equal %w[ S256 ], server["code_challenge_methods_supported"]
    assert server["client_id_metadata_document_supported"]
    assert server["authorization_response_iss_parameter_supported"]

    get server["authorization_endpoint"], params: request_from_the_client
    assert_redirected_to new_session_path

    sign_in
    get server["authorization_endpoint"], params: request_from_the_client
    assert_response :ok
    assert_select "h1", "Authorize Claude"
    assert_includes response.body, "will be able to view and change the same records as you"
    assert_includes response.body, "claude.example"

    assert_difference -> { @user.oauths.count }, 1 do
      post user_oauth_path, params: request_from_the_client
    end
    back = URI.parse(response.location)
    answer = URI.decode_www_form(back.query).to_h
    assert_equal [ "claude.example", "/callback", "xyz", server["issuer"] ], [ back.host, back.path, answer["state"], answer["iss"] ]

    reset!
    https!
    assert_difference -> { @user.access_tokens.count }, 1 do
      post server["token_endpoint"], params: token_request_for(answer["code"])
    end
    assert_response :ok
    assert_equal "no-store", response.headers["Cache-Control"]
    token = response.parsed_body
    assert_equal "Bearer", token["token_type"]

    access_token = @user.access_tokens.find_by!(token: token["access_token"])
    assert_equal [ "Claude", "write" ], [ access_token.name, access_token.permission ]
    assert_equal access_token, @user.oauths.sole.access_token

    post mcp_path, params: { jsonrpc: "2.0", id: 1, method: "tools/list", params: { _meta: { "io.modelcontextprotocol/protocolVersion" => "2026-07-28" } } }.to_json,
      headers: { "Content-Type" => "application/json", "Authorization" => "Bearer #{token["access_token"]}", "MCP-Protocol-Version" => "2026-07-28", "Mcp-Method" => "tools/list" }
    assert_equal %w[ index show create update destroy ], response.parsed_body.dig("result", "tools").pluck("name")
  end

  test "a client of the JSON API signs a user in the same way, and its token reads and writes" do
    get api_clients_path, as: :json
    assert_response :unauthorized
    get response.headers["WWW-Authenticate"][/resource_metadata="([^"]+)"/, 1]
    assert_equal [ "https://www.example.com/api_clients", [ "https://www.example.com" ] ], response.parsed_body.values_at("resource", "authorization_servers")

    sign_in
    code = authorize
    reset!
    https!
    post user_oauth_access_token_path, params: token_request_for(code)
    token = { "Authorization" => "Bearer #{response.parsed_body["access_token"]}" }

    post api_clients_path, params: { name: "Reports" }, headers: token, as: :json
    assert_response :created
    get api_clients_path, headers: token, as: :json
    assert_equal [ "Reports" ], response.parsed_body.pluck("name")
  end

  test "a code works once, only with the client's proof, only for that client and return address, and only for five minutes" do
    sign_in

    assert_no_difference "User::AccessToken.count" do
      [ { code_verifier: "another-verifier" }, { client_id: "https://other.example/client" }, { redirect_uri: "https://other.example/callback" } ].each do |wrong|
        post user_oauth_access_token_path, params: token_request_for(authorize).merge(wrong)
        assert_response :bad_request
        assert_equal({ "error" => "invalid_grant" }, response.parsed_body)
      end

      code = authorize
      travel 6.minutes do
        post user_oauth_access_token_path, params: token_request_for(code)
        assert_response :bad_request
      end
    end

    code = authorize
    post user_oauth_access_token_path, params: token_request_for(code)
    assert_response :ok
    assert_no_difference "User::AccessToken.count" do
      post user_oauth_access_token_path, params: token_request_for(code)
      assert_response :bad_request
    end
  end

  test "a user who cancels sends the client back with nothing" do
    sign_in

    assert_no_difference "User::Oauth.count" do
      delete user_oauth_path, params: request_from_the_client
    end
    assert_equal({ "error" => "access_denied", "state" => "xyz", "iss" => "https://www.example.com" }, URI.decode_www_form(URI.parse(response.location).query).to_h)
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

  test "a client whose metadata has no name, or a return address that is neither HTTPS nor on the user's machine, is refused" do
    sign_in

    get new_user_oauth_path, params: request_from_the_client(client_id: NAMELESS)
    assert_includes response.body, "Client is not a client this application can read."

    get new_user_oauth_path, params: request_from_the_client(redirect_uri: "http://claude.example/callback")
    assert_includes response.body, "Redirect uri is not an address Claude may be sent back to."
  end

  test "a client on the user's own machine is sent back to whichever port it listens on" do
    sign_in

    post user_oauth_path, params: request_from_the_client(redirect_uri: "http://localhost:53124/callback")
    assert_equal [ "localhost", 53124 ], URI.parse(response.location).then { |back| [ back.host, back.port ] }
  end

  test "a request with no code challenge, or one that does not ask for a code, sends the client back with the error" do
    sign_in

    { { code_challenge: "" } => "invalid_request", { code_challenge_method: "plain" } => "invalid_request",
      { response_type: "token" } => "invalid_request" }.each do |wrong, error|
      assert_no_difference "User::Oauth.count" do
        post user_oauth_path, params: request_from_the_client(**wrong)
      end
      assert_equal error, URI.decode_www_form(URI.parse(response.location).query).to_h["error"]
    end
  end

  test "the authorization page is not served as JSON, which an access token could sign in for" do
    get new_user_oauth_path, params: request_from_the_client, headers: bearer(@user, permission: :write), as: :json

    assert_response :not_acceptable
  end

  test "the record of the sign-in goes with its token, however the token is deleted" do
    sign_in
    post user_oauth_access_token_path, params: token_request_for(authorize)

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

    def authorize(**changes)
      post user_oauth_path, params: request_from_the_client(**changes)
      URI.decode_www_form(URI.parse(response.location).query).to_h.fetch("code")
    end

    def token_request_for(code)
      { grant_type: "authorization_code", code: code, client_id: CLAUDE, redirect_uri: CALLBACK, code_verifier: VERIFIER }
    end
end
