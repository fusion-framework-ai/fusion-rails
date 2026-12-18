require_relative "../application_system_test_case"

# Before its first search, a tab's rows are the nested index the tab loaded, not the
# record's page around it.
class SearchingATabTest < ApplicationSystemTestCase
  test "a tab sends no search when the box is emptied before any search" do
    invoice = Invoice.create!(number: "INV-1001")
    invoice.invoice_lines.create!(description: "Design work")
    sign_in_as :one
    visit invoice_url(invoice)
    click_on "Invoice lines"
    assert_selector "#tab-invoice_lines tbody tr", count: 1
    execute_script <<~JS
      window.searchRequests = 0
      document.addEventListener("turbo:before-fetch-request", () => window.searchRequests++)
    JS

    find("#tab-invoice_lines input[name=q]").send_keys("d", :backspace)
    sleep 1

    assert_equal 0, evaluate_script("window.searchRequests")
  end
end
