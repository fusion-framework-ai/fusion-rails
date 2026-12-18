require_relative "../application_system_test_case"

# A response that arrived while someone was still typing used to replace the search
# box. The box's blur then sent the newer text at once, the next response replaced the
# box again, and the two searches went on answering each other until the page was
# reloaded. Each test holds the first response until more has been typed.
class SearchingWhileResponsesOverlapTest < ApplicationSystemTestCase
  setup do
    @invoice = Invoice.create!(number: "INV-1001")
    Invoice.create!(number: "INV-1002")
    Invoice.create!(number: "INV-2001")
    @invoice.invoice_lines.create!(description: "Design work")
    @invoice.invoice_lines.create!(description: "Design review")
    @invoice.invoice_lines.create!(description: "Hosting")
  end

  test "the index keeps what was typed and settles on its rows and count" do
    sign_in_as :one
    visit invoices_url
    hold_back_the_first_response

    search_for "inv", and_then: "-2"

    assert_selector "turbo-frame#auto-collection-invoices-rows tbody tr", count: 1, text: "INV-2001"
    assert_selector "#auto-collection-invoices-count", exact_text: "1"
    assert_equal "inv-2", find("input[name=q]").value
    assert_no_search_after_typing_stops
  end

  test "a tab keeps what was typed, settles on its rows and draws one search bar" do
    sign_in_as :one
    visit invoice_url(@invoice)
    click_on "Invoice lines"
    assert_selector "turbo-frame#auto-collection-invoice_lines-rows tbody tr", count: 3
    hold_back_the_first_response

    search_for "des", and_then: "ign w"

    assert_selector "turbo-frame#auto-collection-invoice_lines-rows tbody tr", count: 1, text: "Design work"
    assert_equal "design w", find("#tab-invoice_lines input[name=q]").value
    assert_selector "#tab-invoice_lines input[name=q]", count: 1
    assert_no_search_after_typing_stops
  end

  private

  # The first response waits until the test releases it, and every search the
  # frame starts is counted.
  def hold_back_the_first_response
    execute_script <<~JS
      window.searchRequests = 0
      document.addEventListener("turbo:before-fetch-request", () => window.searchRequests++)
      const send = window.fetch
      let held = new Promise((resolve) => { window.releaseFirstResponse = resolve })
      window.fetch = async (...args) => {
        const wait = held
        held = null
        const response = await send(...args)
        if (wait) await wait
        return response
      }
    JS
  end

  # The first part's search goes out and is held. The second part is typed, and the
  # first response arrives before the 300 ms wait sends the second search.
  def search_for(first_part, and_then:)
    find("input[name=q]").send_keys(first_part)
    sleep 0.5
    find("input[name=q]").send_keys(and_then)
    execute_script("window.releaseFirstResponse()")
  end

  def assert_no_search_after_typing_stops
    sleep 1.5
    started = evaluate_script("window.searchRequests")
    sleep 1.5
    assert_equal started, evaluate_script("window.searchRequests"), "a search started after typing stopped"
  end
end
