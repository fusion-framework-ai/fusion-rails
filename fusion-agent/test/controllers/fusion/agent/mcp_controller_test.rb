require "test_helper"

class Fusion::Agent::McpControllerTest < ActionDispatch::IntegrationTest
  # The setting is the application's, set in its initializer, and off by default.
  setup do
    Fusion::Agent.offer_tools_over_mcp = true
    @user = users(:barret)
    @token = user_access_tokens(:barrets_claude).token
    @ringo = people(:ringo)
  end

  teardown { Fusion::Agent.offer_tools_over_mcp = false }

  test "nothing is offered until the application says so" do
    Fusion::Agent.offer_tools_over_mcp = false

    call "tools/list"

    assert_response :not_found
  end

  test "a request without a user's access token is refused" do
    call "tools/list", token: nil
    assert_response :unauthorized

    call "tools/list", token: "not-a-token"
    assert_response :unauthorized
    assert_match(/\ABearer/, response.headers["WWW-Authenticate"])
  end

  test "the endpoint is at /agent/mcp, and takes no extension" do
    assert_equal "/agent/mcp", fusion_agent_mcp_path

    post "/agent/mcp.html", params: { jsonrpc: "2.0", id: 1, method: "tools/list" }.to_json, headers: headers(@token)

    assert_response :not_found
  end

  test "a user who may not talk to the assistant may not use its tools" do
    call "tools/list", token: user_access_tokens(:sams_claude).token

    assert_response :forbidden
    assert_equal "application/json", response.media_type
  end

  test "a client the user signed in with OAuth is offered the same tools" do
    https!

    tools = call("tools/list", token: "barrets_claude_oauth_token").dig("result", "tools")

    assert_response :success
    assert_equal %w[ find_people show_person new_person edit_person ], tools.pluck("name")
  end

  test "a signed-in client's token is refused once its hour is up" do
    https!
    travel 2.hours

    call "tools/list", token: "barrets_claude_oauth_token"

    assert_response :unauthorized
    assert_match(/error="invalid_token"/, response.headers["WWW-Authenticate"])
  end

  test "a token issued for another server is not accepted here" do
    https!

    call "tools/list", token: "barrets_claude_elsewhere_oauth_token"

    assert_response :unauthorized
  end

  test "a token is not accepted from a request that claims to be for another host" do
    https!

    post fusion_agent_mcp_path, params: { jsonrpc: "2.0", id: 1, method: "tools/list" }.to_json,
      headers: headers("barrets_claude_oauth_token").merge("X-Forwarded-Host" => "other.example")

    assert_response :unauthorized
  end

  test "a signed-in client of a user with no assistant is refused" do
    https!

    call "tools/list", token: "sams_claude_oauth_token"

    assert_response :forbidden
  end

  test "a deactivated user's client is turned away" do
    https!

    call "tools/list", token: "lees_claude_oauth_token"

    assert_response :unauthorized
  end

  test "a client is told what the server is when it connects" do
    result = call "initialize", protocolVersion: "2025-06-18", capabilities: {},
      clientInfo: { name: "test", version: "1" }

    assert_response :success
    assert_equal "harness-app", result.dig("result", "serverInfo", "name")
    assert_equal %w[ tools ], result.dig("result", "capabilities").keys
  end

  test "a notification is accepted with nothing to say" do
    post fusion_agent_mcp_path, params: { jsonrpc: "2.0", method: "notifications/initialized" }.to_json, headers: headers(@token)

    assert_response :accepted
    assert_empty response.body
  end

  test "a client that asks for the server's own messages is told there are none" do
    get fusion_agent_mcp_path, headers: headers(@token).merge("Accept" => "text/event-stream")

    assert_response :method_not_allowed
  end

  test "the record tools are offered, and a tool of the application's own is not" do
    tools = call("tools/list").dig("result", "tools")

    assert_equal %w[ find_people show_person new_person edit_person ], tools.pluck("name")
    assert tools.all? { |tool| tool.dig("annotations", "readOnlyHint") }, "no tool changes a record"
    assert_equal %w[ query ], tools.first.dig("inputSchema", "required")
  end

  test "a tool that drafts a form says it returns a link" do
    tools = call("tools/list").dig("result", "tools").index_by { |tool| tool["name"] }

    assert_match(/Returns a link/, tools["new_person"]["description"])
    assert_match(/Returns a link/, tools["edit_person"]["description"])
    assert_no_match(/beneath the conversation/, tools["new_person"]["description"])
  end

  test "a find reaches only what the token's user may see" do
    assert_equal [ @ringo.id ], tool_result("find_people", query: "ringo").pluck("id")
    assert_empty tool_result("find_people", query: people(:alice).name)
  end

  test "a found record carries a link to its page, which a conversation's does not" do
    found = tool_result "find_people", query: "ringo"
    shown = tool_result "show_person", id: @ringo.id

    assert_equal "http://www.example.com/people/#{@ringo.id}", found.sole["url"]
    assert_equal "http://www.example.com/people/#{@ringo.id}", shown["url"]
    assert_not @user.find_people(query: "ringo").sole.key?(:url)
  end

  test "a draft too long for a link is refused with what to do instead" do
    result = call("tools/call", name: "new_person", arguments: { name: "Paul " * 2_000 })["result"]

    assert result["isError"]
    assert_match(/too long to pre-fill a form/, result.dig("content", 0, "text"))
  end

  test "a draft too long for a form is refused in a conversation too" do
    @user.start_conversation!

    assert_no_difference "Fusion::Agent::Engagement::ChangeProposal.count" do
      assert_raises(ArgumentError) { @user.new_person(name: "Paul " * 2_000) }
    end
  end

  test "a record the user may not see is an error the client can read" do
    result = call("tools/call", name: "show_person", arguments: { id: people(:alice).id })["result"]

    assert result["isError"]
    assert_match(/No record with that id is visible/, result.dig("content", 0, "text"))
  end

  test "drafting a new record returns a link to its form, filled in, and saves nothing" do
    assert_no_difference [ "Person.count", "Fusion::Agent::Engagement::ChangeProposal.count" ] do
      drafted = tool_result "new_person", name: "Paul McCartney"

      assert_equal "http://www.example.com/people/new?person%5Bname%5D=Paul+McCartney", drafted["link"]
      assert_match(/Give the user this link/, drafted["next"])
    end
  end

  test "drafting a change returns a link to the record's edit form" do
    drafted = tool_result "edit_person", id: @ringo.id, name: "Richard Starkey"

    assert_equal "http://www.example.com/people/#{@ringo.id}/edit?person%5Bname%5D=Richard+Starkey", drafted["link"]
    assert_equal "Ringo Starr", @ringo.reload.name
  end

  test "in a conversation the same tool still puts the form under it" do
    @user.start_conversation!

    assert_difference "Fusion::Agent::Engagement::ChangeProposal.count", 1 do
      assert_match(/form is below the conversation/, @user.new_person(name: "Paul McCartney")[:next])
    end
  end

  test "arguments the tool does not take are refused before it runs" do
    result = call("tools/call", name: "find_people", arguments: { search: "ringo" })["result"]

    assert result["isError"]
    assert_equal "Missing required arguments: query", result.dig("content", 0, "text")
  end

  test "a tool the agent does not use is not there to call" do
    error = call("tools/call", name: "find_anything", arguments: { query: "ringo" })["error"]

    assert_equal "Tool not found: find_anything", error["data"]
  end

  private
    def call(method, token: @token, **params)
      post fusion_agent_mcp_path, params: { jsonrpc: "2.0", id: 1, method: method, params: params.presence }.compact.to_json,
        headers: headers(token)
      response.parsed_body
    end

    def tool_result(name, **arguments)
      JSON.parse(call("tools/call", name: name, arguments: arguments).dig("result", "content", 0, "text"))
    end

    def headers(token)
      { "Content-Type" => "application/json", "Accept" => "application/json, text/event-stream",
        "Authorization" => ("Bearer #{token}" if token) }.compact
    end
end
