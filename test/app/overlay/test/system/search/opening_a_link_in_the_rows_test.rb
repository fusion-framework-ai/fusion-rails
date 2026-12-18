require_relative "../application_system_test_case"

# The rows of an index sit in a Turbo frame, and Turbo loads a link inside a frame into
# that frame. A reminder's row links to its subject, an invoice, whose page has no such
# frame, so the link has to open the page.
class OpeningALinkInTheRowsTest < ApplicationSystemTestCase
  setup do
    @invoice = Invoice.create!(number: "INV-1001")
    Reminder.create!(subject: @invoice, note: "Chase payment")
    Reminder.create!(subject: @invoice, note: "Send statement")
    sign_in_as :one
    visit reminders_url
  end

  test "a link in a row opens its page" do
    first("tbody a[href='#{invoice_path(@invoice)}']").click

    assert_current_path invoice_path(@invoice)
    assert_no_text "Content missing"
  end

  test "a link in a card opens its page" do
    click_on "Card view"
    first("[data-search-target=cards] a[href='#{invoice_path(@invoice)}']").click

    assert_current_path invoice_path(@invoice)
    assert_no_text "Content missing"
  end

  test "a link in the rows a search returned opens its page" do
    find("input[name=q]").send_keys("chase")
    assert_selector "tbody tr", count: 1, text: "Chase payment"
    find("tbody a[href='#{invoice_path(@invoice)}']").click

    assert_current_path invoice_path(@invoice)
    assert_no_text "Content missing"
  end
end
