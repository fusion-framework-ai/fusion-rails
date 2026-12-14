require_relative "../application_system_test_case"

class KeepingTheSidebarOpenTest < ApplicationSystemTestCase
  setup do
    @invoice = Invoice.create!(number: "INV-1042")
    # Narrower than the width at which the sidebar is always shown.
    page.current_window.resize_to(600, 800)
    sign_in_as :one
    visit invoice_url(@invoice)
  end

  test "a link that keeps the sidebar open loads its page with the sidebar open, and the page after it closed" do
    click_on "Open sidebar"
    click_on "All invoices"

    assert_current_path invoices_path
    assert_sidebar_open

    within("#default-sidebar") { click_on "Invoices" }

    assert_selector "h1", text: "Invoices"
    assert_sidebar_closed
  end

  test "the same link loads its page with the sidebar closed when the sidebar was closed" do
    assert_sidebar_closed

    click_on "All invoices"

    assert_current_path invoices_path
    assert_sidebar_closed
  end

  private
    # A closed sidebar is off the screen, not hidden, so its links are still in the page.
    def assert_sidebar_open
      within("#default-sidebar") { assert_link "Invoices", obscured: false }
    end

    def assert_sidebar_closed
      within("#default-sidebar") { assert_link "Invoices", obscured: true }
    end
end
