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

  test "a client is told what the server is when it connects" do
    result = mcp("initialize", protocolVersion: "2025-06-18", capabilities: {}, clientInfo: { name: "Claude" })["result"]

    assert_equal "2025-06-18", result["protocolVersion"]
    assert_equal({ "tools" => {} }, result["capabilities"])
    assert_equal "Dummy", result.dig("serverInfo", "title")

    assert_equal "2025-11-25", mcp("initialize", protocolVersion: "1999-01-01")["result"]["protocolVersion"]
    assert_equal({}, mcp("ping")["result"])
    assert_equal(-32601, mcp("resources/list").dig("error", "code"))
  end

  test "a notification is accepted with nothing to say, and there is no stream of the server's own messages" do
    post mcp_path, params: { jsonrpc: "2.0", method: "notifications/initialized" }.to_json, headers: token_headers(@member)
    assert_response :accepted
    assert_empty response.body

    get mcp_path, headers: token_headers(@member)
    assert_response :method_not_allowed

    post mcp_path, params: "not json", headers: token_headers(@member)
    assert_response :bad_request
    assert_equal(-32700, response.parsed_body.dig("error", "code"))
  end

  test "a token that may write is offered the five actions, each with the resources that offer it by route name" do
    tools = mcp("tools/list", permission: :write).dig("result", "tools").to_h { |tool| [ tool["name"], tool ] }

    assert_equal %w[ index show create update destroy ], tools.keys
    assert_equal %w[ notes organization_people organizations product_notes products ], resources_of(tools["index"])
    assert_equal %w[ organization_approvals organizations product_notes products ], resources_of(tools["create"])
    assert_equal %w[ organizations product_notes products ], resources_of(tools["update"])
    assert_equal %w[ products ], resources_of(tools["destroy"])

    assert_equal %w[ resource id ], tools["update"].dig("inputSchema", "required")
    assert_equal %w[ resource parent_id id attributes ], tools["update"].dig("inputSchema", "properties").keys
    assert_equal "The id of the record that a nested resource belongs to. Needed by product_notes.", tools["update"].dig("inputSchema", "properties", "parent_id", "description")
    assert_equal({ "readOnlyHint" => true, "destructiveHint" => false }, tools["index"]["annotations"])
    assert_equal({ "readOnlyHint" => false, "destructiveHint" => true }, tools["destroy"]["annotations"])
  end

  test "a token that may only read is offered no action that writes, and cannot call one" do
    assert_equal %w[ index show ], mcp("tools/list").dig("result", "tools").pluck("name")

    assert_no_difference "Organization.count" do
      assert_equal "Unknown tool: create", mcp("tools/call", name: "create", arguments: { resource: "organizations", attributes: { name: "Harrisongs" } }).dig("error", "message")
    end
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

    created = call("create", permission: :write, resource: "organizations", attributes: { name: "Harrisongs" })
    assert_equal "Harrisongs", Organization.find(created["id"]).name

    call("update", permission: :write, resource: "organizations", id: @apple.id, attributes: { name: "Apple" })
    assert_equal "Apple", @apple.reload.name
    assert_not @failed
  end

  test "the model's policy decides, and a refusal changes nothing" do
    assert_no_difference "Product.count" do
      refusal = call("destroy", permission: :write, resource: "products", id: @product.id)
      assert @failed
      assert_match(/permission/, refusal["error"])
    end

    assert_difference "Product.count", -1 do
      assert_equal({ "destroyed" => true }, call("destroy", user: @admin, permission: :write, resource: "products", id: @product.id))
    end
  end

  test "a record that is not there, and one that does not save, are errors the client can read" do
    assert_equal "There is no such organization, or you may not see it.", call("show", resource: "organizations", id: 0)["error"]
    assert @failed

    assert_no_difference "Product.count" do
      errors = call("create", user: @admin, permission: :write, resource: "products", attributes: { name: "Let It Be" })["errors"]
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
      call("create", permission: :write, resource: "organization_approvals", parent_id: @apple.id)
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
      assert_equal "There is no such product, or you may not see it.",
        call("create", user: @admin, permission: :write, resource: "product_notes", parent_id: draft.id, attributes: { name: "Mix" })["error"]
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
    assert_equal "destroy takes one of these resources: products.", call("destroy", permission: :write, resource: "organizations", id: @apple.id)["error"]
    assert Organization.exists?(@apple.id)
  end

  private
    def token_headers(user, permission: :read)
      bearer(user, permission: permission).merge("Content-Type" => "application/json", "Accept" => "application/json, text/event-stream")
    end

    def mcp(method, user: @member, permission: :read, **params)
      post mcp_path, params: { jsonrpc: "2.0", id: 1, method: method, params: params.presence }.compact.to_json, headers: token_headers(user, permission: permission)
      assert_response :ok
      response.parsed_body
    end

    def call(action, user: @member, permission: :read, **arguments)
      result = mcp("tools/call", user: user, permission: permission, name: action, arguments: arguments).fetch("result")
      @failed = result["isError"]
      JSON.parse(result.dig("content", 0, "text"))
    end

    def resources_of(tool) = tool.dig("inputSchema", "properties", "resource", "enum").sort
end
