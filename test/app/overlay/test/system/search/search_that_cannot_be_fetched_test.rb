require_relative "../application_system_test_case"

# A search hides the rows and shows a spinner until the response replaces them. A
# request the browser can't send, as when the network is down, gets no response, so
# the rows on screen have to come back with a message that says so.
class SearchThatCannotBeFetchedTest < ApplicationSystemTestCase
  setup do
    Invoice.create!(number: "INV-1001")
    Invoice.create!(number: "INV-2001")
  end

  test "the rows come back with a message, and the same search can be sent again" do
    sign_in_as :one
    visit invoices_url
    assert_selector "turbo-frame#auto-collection-invoices-rows tbody tr", count: 2
    take_the_network_down

    find("input[name=q]").send_keys("inv-2")

    assert_selector "[data-search-target=error]", visible: true, text: "couldn't be loaded"
    assert_selector "turbo-frame#auto-collection-invoices-rows tbody tr", count: 2, visible: true
    assert_no_selector "[data-search-target=spinner]", visible: true

    bring_the_network_back
    find("input[name=q]").send_keys(" ")

    assert_selector "turbo-frame#auto-collection-invoices-rows tbody tr", count: 1
    assert_selector "turbo-frame#auto-collection-invoices-rows tbody tr", text: "INV-2001"
    assert_no_selector "[data-search-target=error]", visible: true
  end

  test "Card view comes back when Card view was chosen" do
    sign_in_as :one
    visit invoices_url
    click_on "Card view"
    take_the_network_down

    find("input[name=q]").send_keys("inv-2")

    assert_selector "[data-search-target=error]", visible: true
    assert_selector "[data-search-target=cards]", visible: true, text: "INV-1001"
    assert_no_selector "[data-search-target=table]", visible: true
    assert_no_selector "[data-search-target=spinner]", visible: true
  end

  test "a page that can't be fetched says so, and Next can be clicked again" do
    20.times { |n| Invoice.create!(number: "INV-#{3001 + n}") }
    sign_in_as :one
    visit invoices_url
    assert_selector "turbo-frame#auto-collection-invoices-rows", text: "Page 1"
    take_the_network_down

    click_on "Next"

    assert_selector "[data-search-target=error]", visible: true
    assert_selector "turbo-frame#auto-collection-invoices-rows", text: "Page 1"

    bring_the_network_back
    click_on "Next"

    assert_selector "turbo-frame#auto-collection-invoices-rows", text: "Page 2"
    assert_no_selector "[data-search-target=error]", visible: true
  end

  test "Next after a search that failed sends that search, not a page of the old rows" do
    21.times { |n| Invoice.create!(number: "INV-#{3001 + n}") }
    sign_in_as :one
    visit invoices_url
    assert_selector "turbo-frame#auto-collection-invoices-rows", text: "Page 1"
    take_the_network_down
    find("input[name=q]").send_keys("inv-2")
    assert_selector "[data-search-target=error]", visible: true

    bring_the_network_back
    click_on "Next"

    assert_selector "turbo-frame#auto-collection-invoices-rows tbody tr", count: 1
    assert_selector "turbo-frame#auto-collection-invoices-rows tbody tr", text: "INV-2001"
    assert_no_selector "[data-search-target=error]", visible: true
    assert_equal "inv-2", find("input[name=q]").value
  end

  test "a search that fails again when Back restores the page can still be sent again" do
    sign_in_as :one
    visit invoices_url
    take_the_network_down
    find("input[name=q]").send_keys("inv-2")
    assert_selector "[data-search-target=error]", visible: true
    bring_the_network_back
    find("tr", text: "INV-1001").click
    assert_no_selector "input[name=q]"
    take_the_network_down

    go_back

    assert_selector "[data-search-target=error]", visible: true
    assert_selector "turbo-frame#auto-collection-invoices-rows tbody tr", count: 2, visible: true

    bring_the_network_back
    find("input[name=q]").send_keys(" ")

    assert_selector "turbo-frame#auto-collection-invoices-rows tbody tr", count: 1
    assert_selector "turbo-frame#auto-collection-invoices-rows tbody tr", text: "INV-2001"
    assert_no_selector "[data-search-target=error]", visible: true
  end

  test "Back after a search that failed fetches that search" do
    sign_in_as :one
    visit invoices_url
    take_the_network_down
    find("input[name=q]").send_keys("inv-2")
    assert_selector "[data-search-target=error]", visible: true
    bring_the_network_back
    find("tr", text: "INV-1001").click
    assert_no_selector "input[name=q]"

    go_back

    assert_selector "turbo-frame#auto-collection-invoices-rows tbody tr", count: 1
    assert_selector "turbo-frame#auto-collection-invoices-rows tbody tr", text: "INV-2001"
    assert_no_selector "[data-search-target=error]", visible: true
    assert_no_selector "[data-search-target=spinner]", visible: true
  end

  test "Next in a tab says it failed, and a second click loads the tab's next page" do
    invoice = Invoice.first
    21.times { |n| invoice.invoice_lines.create!(description: "Line #{n + 1}") }
    sign_in_as :one
    visit invoice_url(invoice)
    click_on "Invoice lines"
    assert_selector "#tab-invoice_lines", text: "Page 1"
    take_the_network_down

    within("#tab-invoice_lines") { click_on "Next" }

    assert_selector "#tab-invoice_lines [data-search-target=error]", visible: true
    assert_selector "#tab-invoice_lines", text: "Page 1"

    bring_the_network_back
    within("#tab-invoice_lines") { click_on "Next" }

    assert_selector "#tab-invoice_lines", text: "Page 2"
    assert_selector "#tab-invoice_lines tbody tr", count: 1
    assert_no_selector "#tab-invoice_lines [data-search-target=error]", visible: true
  end

  test "Next loads its page after that page failed again when Back restored the index" do
    20.times { |n| Invoice.create!(number: "INV-#{3001 + n}") }
    sign_in_as :one
    visit invoices_url
    take_the_network_down
    click_on "Next"
    assert_selector "[data-search-target=error]", visible: true
    bring_the_network_back
    find("tr", text: "INV-1001").click
    assert_no_selector "input[name=q]"
    take_the_network_down
    go_back
    assert_selector "[data-search-target=error]", visible: true

    bring_the_network_back
    click_on "Next"

    assert_selector "turbo-frame#auto-collection-invoices-rows", text: "Page 2"
  end

  test "Next loads its page when the box is back at the search the rows show" do
    21.times { |n| Invoice.create!(number: "INV-#{3001 + n}") }
    sign_in_as :one
    visit invoices_url
    take_the_network_down
    find("input[name=q]").send_keys("inv-2")
    assert_selector "[data-search-target=error]", visible: true
    find("input[name=q]").set("")
    assert_selector "html[data-failures='2']"

    bring_the_network_back
    click_on "Next"

    assert_selector "turbo-frame#auto-collection-invoices-rows", text: "Page 2"
    assert_selector "turbo-frame#auto-collection-invoices-rows tbody tr", count: 3
  end

  test "Next loads its page when the box holds too few letters to search" do
    21.times { |n| Invoice.create!(number: "INV-#{3001 + n}") }
    sign_in_as :one
    visit invoices_url
    take_the_network_down
    find("input[name=q]").send_keys("inv-2")
    assert_selector "[data-search-target=error]", visible: true
    find("input[name=q]").set("in")

    bring_the_network_back
    click_on "Next"

    assert_selector "turbo-frame#auto-collection-invoices-rows", text: "Page 2"
    assert_selector "turbo-frame#auto-collection-invoices-rows tbody tr", count: 3
  end

  test "a page left while the spinner showed has its rows again on Back, with the network down or up" do
    sign_in_as :one
    visit invoices_url
    assert_selector "turbo-frame#auto-collection-invoices-rows tbody tr", count: 2
    hold_back_every_search
    find("input[name=q]").send_keys("inv-2")
    assert_selector "[data-search-target=spinner]", visible: true
    execute_script("Turbo.visit('#{invoice_path(Invoice.first)}')")
    assert_no_selector "input[name=q]"
    take_the_network_down

    go_back

    assert_selector "[data-search-target=error]", visible: true
    assert_selector "turbo-frame#auto-collection-invoices-rows tbody tr", count: 2, visible: true
    assert_no_selector "[data-search-target=spinner]", visible: true

    bring_the_network_back
    find("input[name=q]").send_keys(" ")

    assert_selector "turbo-frame#auto-collection-invoices-rows tbody tr", count: 1
    assert_no_selector "[data-search-target=error]", visible: true
  end

  private

  # A search gets no answer, so the spinner stays, and every other request is sent.
  def hold_back_every_search
    execute_script <<~JS
      window.sendRequest = window.fetch
      window.fetch = (...args) => String(args[0].url || args[0]).includes("q=") ? new Promise(() => {}) : window.sendRequest(...args)
    JS
  end

  # Every request fails the way the browser fails one it can't send, and the page
  # counts the failures.
  def take_the_network_down
    execute_script <<~JS
      window.sendRequest ||= window.fetch
      window.fetch = () => Promise.reject(new TypeError("Failed to fetch"))
      window.countFailures ||= document.addEventListener("turbo:fetch-request-error", () => {
        document.documentElement.dataset.failures = Number(document.documentElement.dataset.failures || 0) + 1
      }) || true
    JS
  end

  def bring_the_network_back
    execute_script("window.fetch = window.sendRequest")
  end
end
