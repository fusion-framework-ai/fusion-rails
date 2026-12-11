require_relative "../application_system_test_case"

class AttachingAFileTest < ApplicationSystemTestCase
  test "a file added in the editor is posted with the comment, as a link" do
    invoice = Invoice.create!(number: "INV-1042")
    file = Rails.root.join("tmp/totals.csv")
    File.write(file, "Total,100\n")
    sign_in_as :one
    visit invoice_url(invoice, tab: :comments)

    find("lexxy-editor [contenteditable]").send_keys "The totals."
    # The toolbar's button opens the browser's own file dialog, which only Playwright can answer.
    page.driver.with_playwright_page do |browser|
      browser.expect_file_chooser { browser.locator("lexxy-editor button[name=file]").click }.set_files(file.to_s)
    end
    assert_selector "lexxy-editor figure", text: "totals.csv"
    click_on "Comment"

    assert_selector "##{dom_id(invoice, :comment_list)} a", text: "totals.csv"
  end
end
