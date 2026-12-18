require_relative "../application_system_test_case"

# Table or Card view is the person's choice, kept in the browser. The rows a search
# returns, the next visit, and a page Turbo shows again from its saved copy when
# someone presses Back all show the chosen view.
class KeepingCardViewTest < ApplicationSystemTestCase
  setup do
    @invoice = Invoice.create!(number: "INV-1001")
    Invoice.create!(number: "INV-2001")
    @invoice.invoice_lines.create!(description: "Design work")
  end

  test "Card view stays through a search and the next visit" do
    sign_in_as :one
    visit invoices_url
    click_on "Card view"
    assert_selector "[data-search-target=cards]", visible: true
    assert_no_selector "[data-search-target=table]", visible: true

    find("input[name=q]").send_keys("inv-2")
    assert_selector "[data-search-target=cards]", visible: true, text: "INV-2001"
    assert_no_selector "[data-search-target=cards]", text: "INV-1001"
    assert_no_selector "[data-search-target=table]", visible: true

    visit invoices_url
    assert_selector "[data-search-target=cards]", visible: true
    assert_no_selector "[data-search-target=table]", visible: true
  end

  test "Card view chosen on a record's page shows on the index after pressing Back" do
    sign_in_as :one
    visit invoices_url
    assert_selector "[data-search-target=table]", visible: true
    find("tr", text: "INV-1001").click
    click_on "Invoice lines"
    within("#tab-invoice_lines") { click_on "Card view" }

    go_back

    assert_selector "[data-search-target=cards]", visible: true, text: "INV-1001"
    assert_no_selector "[data-search-target=table]", visible: true
  end
end
