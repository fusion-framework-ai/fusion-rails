# frozen_string_literal: true

require "dummy_helper"

class McpTest < ActionDispatch::IntegrationTest
  setup do
    @member = sign_up
    @admin = sign_up("george@example.com", role: :admin)
    @apple = Organization.create!(name: "Apple Corps")
    @product = @apple.products.create!(name: "Abbey Road", status: :active)
  end

  test "a request without a token, or with one nobody issued, is refused" do
    [ {}, { "Authorization" => "Bearer nobody-issued-this" } ].each do |headers|
      post mcp_path, params: { jsonrpc: "2.0", id: 1, method: "tools/list" }.to_json, headers: headers.merge("Content-Type" => "application/json")

      assert_response :unauthorized
      assert_equal %(Bearer resource_metadata="http://www.example.com/.well-known/oauth-protected-resource/mcp"), response.headers["WWW-Authenticate"]
    end
  end

  test "a client discovers what the server is and which protocol version it speaks" do
    result = mcp("server/discover")["result"]

    assert_equal [ "complete", [ "2026-07-28" ], { "tools" => {} } ], result.values_at("resultType", "supportedVersions", "capabilities")
    assert_equal "Dummy", result.dig("_meta", "io.modelcontextprotocol/serverInfo", "title")
    assert_equal [ 300_000, "public" ], result.values_at("ttlMs", "cacheScope")
  end

  test "a request for another protocol version, or whose headers do not match its body, is refused" do
    assert_equal [ -32020, [ "2026-07-28" ] ], refusal(:bad_request, "initialize", { "MCP-Protocol-Version" => nil }).then { |error| [ error["code"], error.dig("data", "supported") ] }
    assert_equal({ "supported" => [ "2026-07-28" ], "requested" => "2025-11-25" }, refusal(:bad_request, "tools/list", { "MCP-Protocol-Version" => "2025-11-25" })["data"])
    assert_equal(-32020, refusal(:bad_request, "tools/list", { "Mcp-Method" => "tools/call" })["code"])
    assert_equal(-32020, refusal(:bad_request, "tools/call", { "Mcp-Name" => "destroy" }, name: "index", arguments: { resource: "organizations" })["code"])
    assert_equal(-32601, refusal(:not_found, "resources/list")["code"])
    assert_equal(-32602, refusal(:bad_request, "tools/call", name: "archive")["code"])
  end

  test "the document that says where to sign in is open to a client with no token, from any site" do
    [ "/.well-known/oauth-protected-resource/mcp", "/.well-known/oauth-authorization-server" ].each do |address|
      get address, headers: { "Origin" => "https://inspector.example" }

      assert_response :ok
      assert_equal [ "http://www.example.com", "http://www.example.com/user/oauth/new" ], response.parsed_body.values_at("issuer", "authorization_endpoint")
    end
  end

  test "a _meta that is not an object holds no protocol version, so the request is refused" do
    [ [ "2026-07-28" ], 5, true ].each do |not_an_object|
      post mcp_path, params: { jsonrpc: "2.0", id: 1, method: "tools/list", params: { _meta: not_an_object } }.to_json, headers: token_headers(@member, "tools/list")

      assert_response :bad_request
      assert_equal(-32020, response.parsed_body.dig("error", "code"))
    end
  end

  test "a request from a page on another site is refused" do
    post mcp_path, params: body("tools/list"), headers: token_headers(@member, "tools/list").merge("Origin" => "https://evil.example")

    assert_response :forbidden
  end

  test "a notification is accepted with nothing to say, and there is no stream of the server's own messages" do
    post mcp_path, params: { jsonrpc: "2.0", method: "notifications/cancelled" }.to_json, headers: token_headers(@member)
    assert_response :accepted
    assert_empty response.body

    get mcp_path, headers: token_headers(@member)
    assert_response :method_not_allowed
  end

  test "a body that is not JSON, or not a JSON-RPC request, is an error the client can read" do
    post mcp_path, params: "not json", headers: token_headers(@member)
    assert_response :bad_request
    assert_equal(-32700, response.parsed_body.dig("error", "code"))

    [ [ { jsonrpc: "2.0", id: 1, method: "tools/list" } ], "tools/list", { jsonrpc: "2.0", id: 1, method: "tools/list", params: "all" },
      { jsonrpc: "2.0", id: 1, method: "tools/list", params: [ 1 ] }, { jsonrpc: "2.0", id: 1 } ].each do |not_a_request|
      post mcp_path, params: not_a_request.to_json, headers: token_headers(@member, "tools/list")
      assert_response :bad_request
      assert_equal(-32600, response.parsed_body.dig("error", "code"), not_a_request.inspect)
    end
  end

  test "a call whose arguments are not an object, or whose page is not a number, is answered and raises nothing" do
    [ [ 1 ], 5, "organizations" ].each do |not_an_object|
      error = refusal(:bad_request, "tools/call", name: "index", arguments: not_an_object)
      assert_equal [ -32602, "The arguments of index must be an object." ], error.values_at("code", "message")
    end

    21.times { |number| Organization.create!(name: "Label #{number}") }
    [ { number: 1 }, [ 1 ], "first" ].each do |not_a_number|
      assert_equal 20, call("index", resource: "organizations", page: not_a_number)["records"].size
    end
  end

  test "a client is offered the five actions, each with the resources that offer it by route name" do
    tools = mcp("tools/list").dig("result", "tools").to_h { |tool| [ tool["name"], tool ] }

    assert_equal %w[ index show create update destroy ], tools.keys
    assert_equal %w[ notes organization_people organizations product_notes products ], resources_of(tools["index"])
    assert_equal %w[ organization_approvals organizations product_notes products ], resources_of(tools["create"])
    assert_equal %w[ organizations product_notes products ], resources_of(tools["update"])
    assert_equal %w[ organizations product_notes products ], resources_of(tools["destroy"])

    assert_equal %w[ resource id ], tools["update"].dig("inputSchema", "required")
    assert_equal %w[ resource parent_id id attributes ], tools["update"].dig("inputSchema", "properties").keys
    assert_equal "The id of the record that a nested resource belongs to. Needed by product_notes.", tools["update"].dig("inputSchema", "properties", "parent_id", "description")
    assert_equal({ "readOnlyHint" => true, "destructiveHint" => false }, tools["index"]["annotations"])
    assert_equal({ "readOnlyHint" => false, "destructiveHint" => true }, tools["destroy"]["annotations"])
  end

  test "a browser session signs nobody in, because an API controller takes an access token only" do
    post session_path, params: { email_address: @member.email_address, password: "a-long-enough-password" }
    assert cookies[:session_id].present?

    post mcp_path, params: body("tools/list"), headers: token_headers(@member, "tools/list").except("Authorization")

    assert_response :unauthorized
  end

  test "a token that may only read is refused, as it is for any POST" do
    post mcp_path, params: body("tools/list"), headers: token_headers(@member, "tools/list", permission: :read)

    assert_response :unauthorized
  end

  test "index finds a resource's records a page at a time" do
    21.times { |number| Organization.create!(name: "Label #{number}") }

    first = call("index", resource: "organizations")
    assert_equal 20, first["records"].size
    assert_equal 2, first["next_page"]
    assert_nil call("index", resource: "organizations", page: 2)["next_page"]

    assert_equal [ "Apple Corps" ], call("index", resource: "organizations", query: "apple")["records"].pluck("name")
  end

  test "show, create and update run the auto controller's own actions" do
    assert_equal organization_url(@apple), call("show", resource: "organizations", id: @apple.id)["url"]

    created = call("create", resource: "organizations", attributes: { name: "Harrisongs" })
    assert_equal "Harrisongs", Organization.find(created["id"]).name

    call("update", resource: "organizations", id: @apple.id, attributes: { name: "Apple" })
    assert_equal "Apple", @apple.reload.name
    assert_not @failed
  end

  test "the model's policy decides, and a refusal changes nothing" do
    assert_no_difference "Product.count" do
      refusal = call("destroy", resource: "products", id: @product.id)
      assert @failed
      assert_match(/permission/, refusal["error"])
    end

    assert_difference "Product.count", -1 do
      assert_equal({ "destroyed" => true }, call("destroy", user: @admin, resource: "products", id: @product.id))
    end
  end

  test "a record that is not there, and one that does not save, are errors the client can read" do
    assert_equal "There is no such record, or you may not see it.", call("show", resource: "organizations", id: 0)["error"]
    assert @failed

    assert_no_difference "Product.count" do
      errors = call("create", user: @admin, resource: "products", attributes: { name: "Let It Be" })["errors"]
      assert_equal [ "must exist" ], errors["organization"]
      assert @failed
    end
  end

  test "a nested resource takes its parent's id, and reaches only that parent's records" do
    @apple.people.create!(first_name: "Ringo", last_name: "Starr", telephone_number: "555 0100")
    Organization.create!(name: "Harrisongs").people.create!(first_name: "George", last_name: "Harrison")

    assert_equal [ "Ringo Starr" ], call("index", resource: "organization_people", parent_id: @apple.id)["records"].pluck("name")
    assert_equal "index of organization_people needs parent_id.", call("index", resource: "organization_people")["error"]

    assert_difference -> { @apple.approvals.count }, 1 do
      call("create", resource: "organization_approvals", parent_id: @apple.id)
    end
  end

  test "a field level policy check withholds an attribute from a user who may not read it" do
    ringo = @apple.people.create!(first_name: "Ringo", last_name: "Starr", telephone_number: "555 0100")

    assert_nil call("show", resource: "organization_people", parent_id: @apple.id, id: ringo.id)["telephone_number"]
    assert_equal "555 0100", call("show", user: @admin, resource: "organization_people", parent_id: @apple.id, id: ringo.id)["telephone_number"]
  end

  test "a parent outside the nested controller's parent_scope is not found" do
    draft = @apple.products.create!(name: "Get Back", status: :draft)

    assert_no_difference "Note.count" do
      assert_equal "There is no such record, or you may not see it.",
        call("create", user: @admin, resource: "product_notes", parent_id: draft.id, attributes: { name: "Mix" })["error"]
    end
  end

  test "a model with no api: answers JSON for the actions it offers with mcp:, and for no other" do
    note = Note.create!(name: "Mix", owner: @member)

    assert_equal [ "Mix" ], call("index", resource: "notes")["records"].pluck("name")

    get notes_path, headers: bearer(@member), as: :json
    assert_equal [ "Mix" ], response.parsed_body.pluck("name")

    patch note_path(note), params: { name: "Master" }, headers: bearer(@member, permission: :write), as: :json
    assert_response :not_acceptable
    get notes_path(format: :jsonapi), headers: bearer(@member)
    assert_response :not_acceptable
  end

  test "a resource that does not offer the action is refused, naming the ones that do" do
    assert_no_difference "Person.count" do
      assert_equal "create takes one of these resources: organization_approvals, organizations, product_notes, and products.",
        call("create", resource: "organization_people", parent_id: @apple.id, attributes: { name: "Ringo Starr" })["error"]
    end
  end

  private
    def token_headers(user, method = nil, name = nil, permission: :write)
      bearer(user, permission: permission).merge("Content-Type" => "application/json", "Accept" => "application/json, text/event-stream",
        "MCP-Protocol-Version" => "2026-07-28", "Mcp-Method" => method, "Mcp-Name" => name).compact
    end

    def body(method, **params)
      { jsonrpc: "2.0", id: 1, method: method, params: params.merge(_meta: { "io.modelcontextprotocol/protocolVersion" => "2026-07-28" }) }.to_json
    end

    def mcp(method, user: @member, permission: :write, **params)
      post mcp_path, params: body(method, **params), headers: token_headers(user, method, params[:name], permission: permission)
      assert_response :ok
      response.parsed_body
    end

    def refusal(status, method, headers = {}, **params)
      post mcp_path, params: body(method, **params), headers: token_headers(@member, method, params[:name]).merge(headers).compact
      assert_response status
      response.parsed_body.fetch("error")
    end

    def call(action, user: @member, permission: :write, **arguments)
      result = mcp("tools/call", user: user, permission: permission, name: action, arguments: arguments).fetch("result")
      @failed = result["isError"]
      JSON.parse(result.dig("content", 0, "text"))
    end

    def resources_of(tool) = tool.dig("inputSchema", "properties", "resource", "enum").sort
end
