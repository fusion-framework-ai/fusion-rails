require "test_helper"

class McpTest < ActionDispatch::IntegrationTest
  setup do
    @token = users(:one).access_tokens.create!(name: "Claude", permission: :write).token
    @invoice = Invoice.create!(number: "INV-1001")
    @invoice.invoice_lines.create!(description: "Design")
  end

  test "a client is offered each action, with the resources that offer it by route name" do
    tools = mcp("tools/list").dig("result", "tools").to_h { |tool| [ tool["name"], tool.dig("inputSchema", "properties", "resource", "enum") ] }

    assert_equal({ "index" => %w[ invoice_invoice_lines invoices ], "show" => %w[ invoice_invoice_lines invoices ],
      "create" => %w[ invoices ], "update" => %w[ invoices ], "destroy" => %w[ invoices ] }, tools.transform_values(&:sort))
  end

  test "a client finds, shows, creates and changes an invoice, and reads its lines" do
    assert_equal [ "INV-1001" ], call("index", resource: "invoices", query: "1001")["records"].pluck("number")
    assert_equal invoice_url(@invoice), call("show", resource: "invoices", id: @invoice.id)["url"]
    assert_equal [ "Design" ], call("index", resource: "invoice_invoice_lines", parent_id: @invoice.id)["records"].pluck("description")

    created = call("create", resource: "invoices", attributes: { number: "INV-1002", status: "sent" })
    assert Invoice.find(created["id"]).sent?

    call("update", resource: "invoices", id: @invoice.id, attributes: { number: "INV-1001-A" })
    assert_equal "INV-1001-A", @invoice.reload.number
  end

  test "a token that may only read is refused, as it is for any POST" do
    mcp("tools/list", token: users(:one).access_tokens.create!(name: "Script").token)

    assert_response :unauthorized
  end

  private
    def mcp(method, token: @token, **params)
      post mcp_path, params: { jsonrpc: "2.0", id: 1, method: method, params: params.merge(_meta: { "io.modelcontextprotocol/protocolVersion" => "2026-07-28" }) }.to_json,
        headers: { "Content-Type" => "application/json", "Accept" => "application/json, text/event-stream", "Authorization" => "Bearer #{token}",
          "MCP-Protocol-Version" => "2026-07-28", "Mcp-Method" => method, "Mcp-Name" => params[:name] }.compact
      response.parsed_body
    end

    def call(action, **arguments)
      JSON.parse(mcp("tools/call", name: action, arguments: arguments).dig("result", "content", 0, "text"))
    end
end
