require "test_helper"

class Fusion::Agent::Oauth::SignInTest < ActionDispatch::IntegrationTest
  CALLBACK = "https://claude.example/callback"
  VERIFIER = "a-code-verifier-of-at-least-forty-three-characters"

  setup do
    https!
    claude.https!
  end

  test "a user signs Claude in to an agent with OAuth, and later disconnects it" do
    # Claude calls the agent's endpoint with no token, and is told where to learn how to sign in.
    call nil, "tools/list"
    claude.assert_response :unauthorized
    challenge = claude.response.headers["WWW-Authenticate"]
    assert_match(/\ABearer scope="read", resource_metadata="/, challenge)

    # The first document names the endpoint and who signs users in for it.
    claude.get challenge[/resource_metadata="([^"]+)"/, 1]
    claude.assert_response :success
    resource = claude.response.parsed_body
    assert_equal "https://www.example.com/agent/mcp/chat", resource["resource"]
    assert_equal [ "https://www.example.com" ], resource["authorization_servers"]

    # The second says how: by code, with a challenge, as a client that names itself by a document.
    claude.get "#{resource["authorization_servers"].sole}/.well-known/oauth-authorization-server"
    claude.assert_response :success
    server = claude.response.parsed_body
    assert_equal %w[ S256 ], server["code_challenge_methods_supported"]
    assert_equal %w[ authorization_code refresh_token ], server["grant_types_supported"]
    assert_equal %w[ none ], server["token_endpoint_auth_methods_supported"]
    assert server["client_id_metadata_document_supported"]

    # Claude sends the user's browser to the consent page. The user is signed in.
    sign_in_as users(:barret)
    get server["authorization_endpoint"], params: authorization_request(resource["resource"])
    assert_response_success with_title: "Connect Claude?"
    assert_includes response.body, "Harness App Chat"
    assert_includes response.body, "barret@example.com"
    assert_includes response.body, "claude.example"
    assert_submit_button "Connect", to: oauth_authorization_path
    assert_submit_button "Cancel", to: oauth_authorization_path

    # The user connects it, and the browser goes back to Claude with a code.
    post oauth_authorization_path, params: form_fields("post")
    assert_response :redirect
    returned = Rack::Utils.parse_query(URI.parse(response.location).query)
    assert_equal CALLBACK, response.location.split("?").first
    assert_equal "kept-by-claude", returned["state"]

    # Claude exchanges the code for a token that lasts an hour, and one to renew it with.
    claude.post server["token_endpoint"], params: { grant_type: "authorization_code", code: returned["code"],
      client_id: "claude", redirect_uri: CALLBACK, code_verifier: VERIFIER, resource: resource["resource"] }
    claude.assert_response :success
    issued = claude.response.parsed_body
    assert_equal 3600, issued["expires_in"]

    # With the token, it is offered the user's record tools.
    tools = call(issued["access_token"], "tools/list").dig("result", "tools")
    assert_equal %w[ find_people show_person new_person edit_person ], tools.pluck("name")

    # When the hour is up it renews the token, and the old one stops working.
    claude.post server["token_endpoint"], params: { grant_type: "refresh_token", refresh_token: issued["refresh_token"], client_id: "claude" }
    claude.assert_response :success
    renewed = claude.response.parsed_body
    call renewed["access_token"], "tools/list"
    claude.assert_response :success
    call issued["access_token"], "tools/list"
    claude.assert_response :unauthorized

    # The user finds Claude among their connected apps, with the agent it uses, and disconnects it.
    get oauth_authorized_applications_path
    assert_response_success with_title: "Connected apps"
    assert_table_row "Claude", with: [ "Chat" ]
    assert_submit_button "Disconnect", to: oauth_authorized_application_path(oauth_applications(:claude))
    delete oauth_authorized_application_path(oauth_applications(:claude)), params: form_fields("delete")
    assert_redirected_to oauth_authorized_applications_url
    follow_redirect!
    assert_no_table_row "Claude"

    # The page still says how to connect an app to the agent, with its address and each
    # command to copy. It leaves out the agent that the user's role does not allow.
    assert_select "#connect-an-app code", "https://www.example.com/agent/mcp/chat"
    assert_select "#connect-an-app code", "claude mcp add --transport http harness-app-chat https://www.example.com/agent/mcp/chat"
    assert_select "#connect-an-app code", "codex mcp add harness-app-chat --url https://www.example.com/agent/mcp/chat"
    assert_select "#connect-an-app code", text: /directory/, count: 0

    # Claude's token no longer works, and neither does renewing it.
    call renewed["access_token"], "tools/list"
    claude.assert_response :unauthorized
    assert_match(/error="invalid_token"/, claude.response.headers["WWW-Authenticate"])
    claude.post server["token_endpoint"], params: { grant_type: "refresh_token", refresh_token: renewed["refresh_token"], client_id: "claude" }
    claude.assert_response :bad_request
  end

  # Doorkeeper looks claude.ai's address up itself before it fetches, so this test and
  # the next need DNS even when the cassette answers the request.
  test "claude.ai names itself by its metadata document, which is read when the user arrives" do
    sign_in_as users(:barret)

    VCR.use_cassette("oauth/claude_client_metadata") do
      get oauth_authorization_path, params: authorization_request.merge(
        client_id: "https://claude.ai/oauth/mcp-oauth-client-metadata", redirect_uri: "https://claude.ai/api/mcp/auth_callback")
    end

    assert_response_success with_title: "Connect claude.ai: Claude?"
    assert_equal "read", Doorkeeper::Application.find_by!(uid: "https://claude.ai/oauth/mcp-oauth-client-metadata").scopes.to_s
  end

  test "Claude Code is sent back to the user's own machine, on whichever port it listens" do
    sign_in_as users(:barret)

    VCR.use_cassette("oauth/claude_code_client_metadata") do
      get oauth_authorization_path, params: authorization_request.merge(
        client_id: "https://claude.ai/oauth/claude-code-client-metadata", redirect_uri: "http://localhost:52417/callback")
    end

    assert_response_success with_title: "Connect claude.ai: Claude Code?"
    assert_includes response.body, "localhost"
  end

  test "a user who cancels sends Claude back with nothing" do
    sign_in_as users(:barret)
    get oauth_authorization_path, params: authorization_request
    assert_response :success

    delete oauth_authorization_path, params: form_fields("delete")

    assert_response :redirect
    assert_equal "access_denied", Rack::Utils.parse_query(URI.parse(response.location).query)["error"]
    assert_empty Doorkeeper::AccessGrant.all
  end

  test "a user without an agent's role cannot connect a client to it" do
    sign_in_as users(:sam)

    get oauth_authorization_path, params: authorization_request
    assert_response :forbidden
    assert_no_submit_button to: oauth_authorization_path

    post oauth_authorization_path, params: authorization_request
    assert_response :forbidden
    assert_empty Doorkeeper::AccessGrant.all
  end

  test "a user connects a client to the agent their role allows, and the page says what it is for" do
    sign_in_as users(:sam)

    get oauth_authorization_path, params: authorization_request("https://www.example.com/agent/mcp/directory")
    assert_response_success with_title: "Connect Claude?"
    assert_includes response.body, "Harness App Directory"
    assert_includes response.body, "Look people up"

    post oauth_authorization_path, params: form_fields("post")
    assert_response :redirect
    assert_equal "https://www.example.com/agent/mcp/directory", Doorkeeper::AccessGrant.sole.resource

    get oauth_authorized_applications_path
    assert_select "#connect-an-app code", "https://www.example.com/agent/mcp/directory"
    assert_select "#connect-an-app code", text: %r{agent/mcp/chat}, count: 0
  end

  # No cassette is open, so a fetch of the client's document would fail the test.
  test "a user without the agent's role cannot make the application read a client's document" do
    sign_in_as users(:sam)

    get oauth_authorization_path, params: authorization_request.merge(client_id: "https://claude.ai/oauth/mcp-oauth-client-metadata")

    assert_response :forbidden
    assert_not Doorkeeper::Application.exists?(uid: "https://claude.ai/oauth/mcp-oauth-client-metadata")
  end

  test "the consent page is not served as JSON, which an access token could sign in for" do
    sign_in_as users(:barret)

    get oauth_authorization_path, params: authorization_request, headers: { "Accept" => "application/json" }
    assert_response :not_acceptable

    post oauth_authorization_path, params: authorization_request, headers: { "Accept" => "application/json" }
    assert_response :not_acceptable
    assert_empty Doorkeeper::AccessGrant.all
  end

  test "nobody connects a client without signing in" do
    get oauth_authorization_path, params: authorization_request

    assert_response :unauthorized
  end

  test "a client that sends no code challenge is refused" do
    sign_in_as users(:barret)

    get oauth_authorization_path, params: authorization_request.except(:code_challenge, :code_challenge_method)

    assert_response :bad_request
    assert_select "h1", "Could not connect"
  end

  test "a token is issued for an agent's endpoint or not at all" do
    sign_in_as users(:barret)

    get oauth_authorization_path, params: authorization_request("https://www.example.com/admin")

    assert_response :bad_request
    assert_select "#oauth-error", /resource/
  end

  test "a token is not issued for another server at the same path, nor for none" do
    sign_in_as users(:barret)

    [ "https://other.example/agent/mcp/chat", "https://www.example.com/agent/mcp/form", nil ].each do |resource|
      get oauth_authorization_path, params: authorization_request(resource)
      assert_response :bad_request
      assert_select "h1", "Could not connect"

      post oauth_authorization_path, params: authorization_request(resource)
      assert_response :bad_request
    end
    assert_empty Doorkeeper::AccessGrant.all
  end

  test "the code is exchanged for a token for the endpoint the user consented to, and no other" do
    sign_in_as users(:barret)
    get oauth_authorization_path, params: authorization_request
    post oauth_authorization_path, params: form_fields("post")
    code = Rack::Utils.parse_query(URI.parse(response.location).query)["code"]

    claude.post oauth_token_path, params: { grant_type: "authorization_code", code: code, client_id: "claude",
      redirect_uri: CALLBACK, code_verifier: VERIFIER, resource: "https://www.example.com/agent/mcp/directory" }

    claude.assert_response :bad_request
    assert_empty Doorkeeper::AccessToken.where(resource: "https://www.example.com/agent/mcp/directory")
  end

  test "an agent that does not offer its tools has no document that says who signs users in for it" do
    get "/.well-known/oauth-protected-resource/agent/mcp/form"

    assert_response :not_found
  end

  # The harness's agents are declared for every test, and a declaration cannot be taken
  # back, so for this test the list of them is empty.
  test "the sign-in is not there until an agent offers its tools" do
    offered_over_mcp = Fusion::Agent::Base.method(:offered_over_mcp)
    Fusion::Agent::Base.define_singleton_method(:offered_over_mcp) { [] }

    [ "/.well-known/oauth-authorization-server", "/.well-known/oauth-protected-resource/agent/mcp/chat",
      "/oauth/authorize", "/oauth/authorized_applications" ].each do |path|
      get path
      assert_response :not_found
    end
    [ "/oauth/token", "/oauth/revoke" ].each do |path|
      post path
      assert_response :not_found
    end
  ensure
    Fusion::Agent::Base.define_singleton_method(:offered_over_mcp, offered_over_mcp)
  end

  private
    # Claude is a session of its own: it holds tokens, and no cookie.
    def claude = @claude ||= open_session

    def sign_in_as(user)
      post session_path, params: { user_id: user.id }
    end

    def authorization_request(resource = "https://www.example.com/agent/mcp/chat")
      { client_id: "claude", redirect_uri: CALLBACK, response_type: "code", scope: "read", state: "kept-by-claude",
        code_challenge: Base64.urlsafe_encode64(Digest::SHA256.digest(VERIFIER), padding: false),
        code_challenge_method: "S256", resource: resource }.compact
    end

    # What the browser would send from the page's form that has this method.
    def form_fields(method)
      form = css_select("form").find { |candidate| (candidate.at_css("input[name=_method]")&.[]("value") || candidate["method"]) == method }
      form.css("input[name]").to_h { |input| [ input["name"], input["value"] ] }
    end

    def call(token, method, **params)
      claude.post fusion_agent_mcp_path("chat"), params: { jsonrpc: "2.0", id: 1, method: method, params: params.presence }.compact.to_json,
        headers: { "Content-Type" => "application/json", "Accept" => "application/json, text/event-stream",
          "Authorization" => ("Bearer #{token}" if token) }.compact
      claude.response.parsed_body
    end
end
