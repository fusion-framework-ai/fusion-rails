require "test_helper"

# An MCP client, with one of a user's access tokens, at the endpoint fusion-mcp serves.
class McpTest < ActionDispatch::IntegrationTest
  setup do
    @token = users(:one).access_tokens.create!(name: "Claude", permission: :write).token
    @invoice = Invoice.create!(number: "INV-1001")
    @invoice.invoice_lines.create!(description: "Design")
  end

  test "a client is offered a tool for each action the models name" do
    tools = mcp("tools/list").dig("result", "tools").pluck("name")

    assert_equal %w[ create_invoice find_invoice_invoice_lines find_invoices show_invoice show_invoice_invoice_line update_invoice ], tools.sort
  end

  test "a client finds, shows, creates and changes an invoice, and reads its lines" do
    assert_equal [ "INV-1001" ], call_tool("find_invoices", query: "1001")["records"].pluck("number")
    assert_equal invoice_url(@invoice), call_tool("show_invoice", id: @invoice.id)["url"]
    assert_equal [ "Design" ], call_tool("find_invoice_invoice_lines", invoice_id: @invoice.id)["records"].pluck("description")

    created = call_tool("create_invoice", number: "INV-1002", status: "sent")
    assert Invoice.find(created["id"]).sent?

    call_tool("update_invoice", id: @invoice.id, number: "INV-1001-A")
    assert_equal "INV-1001-A", @invoice.reload.number
  end

  test "a token that may only read is offered no tool that writes" do
    read = users(:one).access_tokens.create!(name: "Script").token

    assert_equal %w[ find_invoice_invoice_lines find_invoices show_invoice show_invoice_invoice_line ],
      mcp("tools/list", token: read).dig("result", "tools").pluck("name").sort
  end

  private
    def mcp(method, token: @token, **params)
      post fusion_mcp_path, params: { jsonrpc: "2.0", id: 1, method: method, params: params.presence }.compact.to_json,
        headers: { "Content-Type" => "application/json", "Accept" => "application/json, text/event-stream", "Authorization" => "Bearer #{token}" }
      response.parsed_body
    end

    def call_tool(name, **arguments)
      JSON.parse(mcp("tools/call", name: name, arguments: arguments).dig("result", "content", 0, "text"))
    end
end
