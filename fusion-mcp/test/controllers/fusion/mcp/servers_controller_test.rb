require "test_helper"

class Fusion::Mcp::ServersControllerTest < ActionDispatch::IntegrationTest
  ALL = %w[ find_projects create_project show_project update_project destroy_project
    find_project_tasks create_project_task show_project_task update_project_task
    create_project_sign_off find_ledgers show_ledger ].freeze
  READS = %w[ find_projects show_project find_project_tasks show_project_task find_ledgers show_ledger ].freeze

  setup do
    @member = sign_up("ringo@example.com", role: :member)
    @token = access_token(@member, permission: :write)
    @organization = Organization.create!(name: "Apple Corps")
    @project = Project.create!(name: "Rooftop concert", organization: @organization)
  end

  test "a request without a token, or with one nobody issued, is told where to sign in" do
    mcp "tools/list", token: nil
    assert_response :unauthorized
    assert_equal "application/json", response.media_type
    assert_match(/\ABearer scope="read write", resource_metadata="http:\/\/www.example.com\/.well-known\/oauth-protected-resource\/mcp"\z/,
      response.headers["WWW-Authenticate"])

    mcp "tools/list", token: "not-a-token"
    assert_response :unauthorized
    assert_match(/error="invalid_token"/, response.headers["WWW-Authenticate"])
  end

  test "the endpoint takes no extension" do
    assert_equal "/mcp", fusion_mcp_path

    post "/mcp.html", params: { jsonrpc: "2.0", id: 1, method: "tools/list" }.to_json,
      headers: { "Content-Type" => "application/json", "Authorization" => "Bearer #{@token}" }

    assert_response :not_found
  end

  test "a token that may write is offered a tool for each action a model names" do
    assert_equal ALL.sort, tool_names.sort
  end

  test "a token that may only read is offered no tool that writes, and cannot call one" do
    read = access_token(@member)

    assert_equal READS.sort, tool_names(token: read).sort

    assert_no_difference "Project.count" do
      refusal = mcp("tools/call", token: read, name: "create_project", arguments: { name: "Let It Be" })
      assert refusal["error"] || refusal.dig("result", "isError"), refusal.inspect
    end
  end

  test "a client the user signed in with OAuth is offered what its scopes allow" do
    https!

    assert_equal READS.sort, tool_names(token: oauth_token(@member)).sort
    assert_equal ALL.sort, tool_names(token: oauth_token(@member, scopes: "read write")).sort
  end

  test "a signed-in client's token is refused once its hour is up" do
    https!

    mcp "tools/list", token: oauth_token(@member, created_at: 2.hours.ago)

    assert_response :unauthorized
  end

  test "a token issued for another server, or for none, is not accepted here" do
    https!

    mcp "tools/list", token: oauth_token(@member, resource: "https://other.example/mcp")
    assert_response :unauthorized

    mcp "tools/list", token: oauth_token(@member, resource: nil)
    assert_response :unauthorized
  end

  # The test application names its host in default_url_options, which would answer for
  # the request. An application that names none takes the host from each request.
  test "a token is not accepted from a request that claims to be for another host" do
    https!
    token = oauth_token(@member)
    named = Fusion::Mcp::ServersController.default_url_options
    Fusion::Mcp::ServersController.default_url_options = {}

    post fusion_mcp_path, params: { jsonrpc: "2.0", id: 1, method: "tools/list" }.to_json,
      headers: { "Content-Type" => "application/json", "Accept" => "application/json, text/event-stream",
        "Authorization" => "Bearer #{token}", "X-Forwarded-Host" => "other.example" }

    assert_response :unauthorized
  ensure
    Fusion::Mcp::ServersController.default_url_options = named
  end

  test "a deactivated user's client is turned away" do
    https!
    token = oauth_token(@member)
    User.define_method(:deactivated?) { true }

    mcp "tools/list", token: token

    assert_response :unauthorized
  ensure
    User.remove_method(:deactivated?)
  end

  test "a client is told what the server is when it connects" do
    server = mcp("initialize", protocolVersion: "2025-06-18", capabilities: {}, clientInfo: { name: "claude", version: "1" })["result"]

    assert_equal "dummy", server.dig("serverInfo", "name")
    assert_equal "Dummy", server.dig("serverInfo", "title")
    assert_match(/as the user who signed in/, server["instructions"])
  end

  test "a notification is accepted with nothing to say" do
    post fusion_mcp_path, params: { jsonrpc: "2.0", method: "notifications/initialized" }.to_json,
      headers: { "Content-Type" => "application/json", "Accept" => "application/json, text/event-stream", "Authorization" => "Bearer #{@token}" }

    assert_response :accepted
  end

  test "a client that asks for the server's own messages is told there are none" do
    get fusion_mcp_path, headers: { "Accept" => "text/event-stream", "Authorization" => "Bearer #{@token}" }

    assert_response :method_not_allowed
  end

  test "a tool says what it does, what it takes and whether it changes anything" do
    tools = mcp("tools/list").dig("result", "tools").index_by { |tool| tool["name"] }

    find = tools.fetch("find_projects")
    assert_equal "Find projects by any part of their details. Leave query out to list them all, 20 to a page.", find["description"]
    assert_equal %w[ open closed ], find.dig("inputSchema", "properties", "status", "enum")
    assert find.dig("annotations", "readOnlyHint")

    create = tools.fetch("create_project")
    assert_equal "Create a project. Returns the saved project, or the errors that stopped it.", create["description"]
    assert_equal({ "type" => "integer", "description" => "The id of the organization." }, create.dig("inputSchema", "properties", "organization_id"))
    assert_equal %w[ open closed ], create.dig("inputSchema", "properties", "status", "enum")
    assert_equal "string", create.dig("inputSchema", "properties", "budget", "type")
    assert_equal({ "type" => "string", "format" => "date" }, create.dig("inputSchema", "properties", "due_on"))
    assert_not create.dig("annotations", "readOnlyHint")
    assert_not create.dig("annotations", "destructiveHint")

    assert tools.fetch("destroy_project").dig("annotations", "destructiveHint")
    assert_equal %w[ id ], tools.fetch("show_project").dig("inputSchema", "required")

    nested = tools.fetch("create_project_task")
    assert_equal %w[ project_id ], nested.dig("inputSchema", "required")
    assert_equal "The id of the project the task belongs to, from find_projects.", nested.dig("inputSchema", "properties", "project_id", "description")
    assert_nil nested.dig("inputSchema", "properties", "project_id_was")
    assert_equal %w[ project_id title done ].sort, nested.dig("inputSchema", "properties").keys.sort
  end

  test "arguments the tool does not take are refused before it runs" do
    refusal = mcp("tools/call", name: "show_project", arguments: { id: @project.id, name: "Abbey Road" })

    assert refusal["error"] || refusal.dig("result", "isError"), refusal.inspect
  end

  test "a find pages its results and filters by an enum" do
    21.times { |number| Project.create!(name: "Session #{number}", organization: @organization, status: :closed) }

    first = call_tool("find_projects", status: "closed")
    assert_equal 20, first["records"].size
    assert_equal 2, first["next_page"]

    second = call_tool("find_projects", status: "closed", page: 2)
    assert_equal 1, second["records"].size
    assert_nil second["next_page"]
  end

  test "a record the policy hides is an error the client can read" do
    ledger = Ledger.create!(name: "Royalties")

    refusal = call_tool("show_ledger", id: ledger.id)

    assert @tool_failed
    assert_match(/permission/, refusal["error"])
    assert_match(/permission/, call_tool("find_ledgers")["error"])
  end

  test "an action the policy refuses changes nothing" do
    assert_no_difference "Project.count" do
      refusal = call_tool("destroy_project", id: @project.id)

      assert @tool_failed
      assert_match(/permission/, refusal["error"])
    end
  end

  test "a record that is not there is an error, and so is a parent outside the controller's scope" do
    assert_equal "There is no such project, or you may not see it.", call_tool("show_project", id: 0)["error"]
    assert @tool_failed

    @project.sign_offs.create!
    assert_no_difference "SignOff.count" do
      assert_equal "There is no such sign off, or you may not see it.", call_tool("create_project_sign_off", project_id: @project.id)["error"]
    end
  end

  test "a record that does not save returns its errors" do
    refusal = call_tool("create_project", name: "", organization_id: @organization.id)

    assert @tool_failed
    assert_equal [ "can't be blank" ], refusal.dig("errors", "name")
  end

  test "a model with no api: answers a tool call, and still refuses a JSON request" do
    task = @project.tasks.create!(title: "Carry the amplifiers")

    assert_equal "Carry the amplifiers", call_tool("show_project_task", project_id: @project.id, id: task.id)["title"]

    get project_task_path(@project, task), headers: { "Authorization" => "Bearer #{@token}" }, as: :json
    assert_response :not_acceptable
  end

  test "a request that claims to be a tool call gains nothing" do
    task = @project.tasks.create!(title: "Carry the amplifiers")

    get project_task_path(@project, task), headers: { "fusion_mcp.tool_call" => "true", "Fusion-Mcp-Tool-Call" => "true" }, as: :json

    assert_response :unauthorized
  end

  test "a tool call is not stopped by forgery protection, and a session's JSON request still is" do
    post session_path, params: { email_address: @member.email_address, password: "a-long-enough-password" }
    ActionController::Base.allow_forgery_protection = true

    assert_equal "Let It Be", open_session.then { |client| client.extend(McpRequests).call_tool("create_project", token: @token, name: "Let It Be", organization_id: @organization.id) }["name"]

    post projects_path, params: { name: "Abbey Road", organization_id: @organization.id }, as: :json
    assert_response :unprocessable_entity
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  test "there is no endpoint when no model offers a tool" do
    Fusion::Mcp::ToolSet.instance_variable_set(:@tools, [])

    mcp "tools/list"

    assert_response :not_found
  ensure
    Fusion::Mcp::ToolSet.reset
  end
end
