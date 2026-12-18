require_relative "../application_system_test_case"

# Previous and Next are links inside the frame a search redraws, so Turbo loads them
# into it: the rows change, and the search bar and what was typed in it stay.
class PagingTest < ApplicationSystemTestCase
  test "Next on an index loads the next page of the search into the rows" do
    21.times { |n| Invoice.create!(number: "INV-#{1001 + n}") }
    Invoice.create!(number: "CRN-1")
    sign_in_as :one
    visit invoices_url
    find("input[name=q]").send_keys("inv")
    assert_selector "#auto-collection-invoices-count", exact_text: "21"

    click_on "Next"

    assert_selector "turbo-frame#auto-collection-invoices-rows", text: "Page 2"
    assert_selector "turbo-frame#auto-collection-invoices-rows tbody tr", count: 1
    assert_equal "inv", find("input[name=q]").value
    assert_current_path invoices_path
  end

  test "Next in a tab loads the tab's next page" do
    invoice = Invoice.create!(number: "INV-1001")
    21.times { |n| invoice.invoice_lines.create!(description: "Line #{n + 1}") }
    sign_in_as :one
    visit invoice_url(invoice)
    click_on "Invoice lines"
    assert_selector "#tab-invoice_lines", text: "Page 1"

    within("#tab-invoice_lines") { click_on "Next" }

    assert_selector "#tab-invoice_lines", text: "Page 2"
    assert_selector "#tab-invoice_lines tbody tr", count: 1
    assert_selector "#tab-invoice_lines input[name=q]", count: 1
    assert_current_path invoice_path(invoice)
  end
end
