require_relative "../application_system_test_case"

# A filter sits in the search bar, outside the frame a search redraws, so it keeps its
# choice while the rows and the count change.
class FilteringTest < ApplicationSystemTestCase
  test "a filter redraws the rows and the count, and keeps its choice through a search" do
    Invoice.create!(number: "INV-1001", status: :draft)
    Invoice.create!(number: "INV-1002", status: :sent)
    Invoice.create!(number: "INV-2001", status: :sent)
    sign_in_as :one
    visit invoices_url

    find("select[name=status]").select("Sent")
    assert_selector "turbo-frame#auto-collection-invoices-rows tbody tr", count: 2
    assert_selector "#auto-collection-invoices-count", exact_text: "2"

    find("input[name=q]").send_keys("inv-2")
    assert_selector "turbo-frame#auto-collection-invoices-rows tbody tr", count: 1, text: "INV-2001"
    assert_selector "#auto-collection-invoices-count", exact_text: "1"
    assert_equal "sent", find("select[name=status]").value

    find("select[name=status] option[value='']").select_option
    assert_selector "#auto-collection-invoices-count", exact_text: "1"
    assert_selector "turbo-frame#auto-collection-invoices-rows tbody tr", count: 1, text: "INV-2001"
    assert_equal "inv-2", find("input[name=q]").value

    find("select[name=status]").select("Draft")
    assert_selector "#auto-collection-invoices-count", exact_text: "0"
  end
end
