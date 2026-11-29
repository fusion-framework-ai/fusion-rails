# frozen_string_literal: true

require "dummy_helper"

# A lifecycle on the pages, against the dummy's Invoice: the status is a badge and a
# filter on the index, and a state record is created under its parent only from a
# state the lifecycle lets it follow.
class HtmlLifecycleTest < ActionDispatch::IntegrationTest
  setup do
    @draft = Invoice.create!(number: "INV-1")
    @issued = Invoice.create!(number: "INV-2", due_on: 30.days.from_now).tap { it.create_issuance! }
    @overdue = Invoice.create!(number: "INV-3", due_on: 2.days.ago).tap { it.create_issuance! }

    user = sign_up
    post session_path, params: { email_address: user.email_address, password: "a-long-enough-password" }
  end

  test "the index shows the status as a badge in the color of its state" do
    get invoices_path

    assert_response :ok
    assert_select "tr", text: /INV-1/ do
      assert_select ".badge.badge-neutral", text: "Draft"
    end
    assert_select "tr", text: /INV-3/ do
      assert_select ".badge.badge-error", text: "Overdue"
    end
  end

  test "the index filters by the status" do
    get invoices_path
    assert_select "select[name=status] option", text: /All Statuses|Draft|Issued|Overdue|Remitted|Canceled/, count: 6

    get invoices_path(status: "overdue")
    assert_select "select[name=status] option[selected]", text: "Overdue"
    assert_match "INV-3", response.body
    assert_no_match "INV-1", response.body
    assert_no_match "INV-2", response.body
  end

  test "a status that names no state finds nothing" do
    get invoices_path(status: "paid")

    assert_response :ok
    assert_no_match "INV-", response.body
  end

  test "the index reads the status of every row from one query for each state record" do
    few = queries { get invoices_path }
    10.times { |number| Invoice.create!(number: "INV-1#{number}").create_issuance! }

    assert_equal few, queries { get invoices_path }
  end

  test "a state record changes the ETag of its parent's page, though it leaves the parent's row as it was" do
    json = bearer(sign_up("reader@example.com")).merge("Accept" => "application/vnd.api+json")
    get invoice_path(@draft), headers: json
    etag = response.headers["ETag"]
    get invoice_path(@draft), headers: json.merge("If-None-Match" => etag)
    assert_response :not_modified

    @draft.create_issuance!
    get invoice_path(@draft), headers: json.merge("If-None-Match" => etag)

    assert_response :ok
  end

  test "a state record is created under a parent in a state it follows" do
    assert_difference -> { Invoice::Issuance.count }, 1 do
      post invoice_issuances_path(@draft)
    end

    assert_redirected_to invoice_path(@draft)
    assert_equal "issued", @draft.reload.status
  end

  test "a state record is refused under a parent in any other state, and the page says why" do
    assert_no_difference -> { Invoice::Remittance.count } do
      post invoice_remittances_path(@draft)
    end

    assert_response :unprocessable_entity
    assert_match "Invoice is draft. It can be remitted only when it is issued or overdue.", response.body
  end

  private
    def queries(&block)
      count = 0
      counter = ->(*, payload) { count += 1 unless payload[:name].in?(%w[ SCHEMA TRANSACTION ]) || payload[:cached] }
      ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &block)
      count
    end
end
