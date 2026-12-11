require_relative "../application_system_test_case"

class MentioningAUserTest < ApplicationSystemTestCase
  include ActiveJob::TestHelper

  setup do
    users(:two).update!(first_name: "Jane", last_name: "Doe")
    @invoice = Invoice.create!(number: "INV-1042")
  end

  test "typing @ offers a user who can see the record, and posting the comment mentions them" do
    sign_in_as :one
    visit invoice_url(@invoice, tab: :comments)

    find("lexxy-editor [contenteditable]").send_keys "Over to @ja"
    assert_selector ".lexxy-prompt-menu__item", text: "Jane Doe"
    find("lexxy-editor [contenteditable]").send_keys :enter
    click_on "Comment"

    assert_selector "##{dom_id(@invoice, :comment_list)}", text: "@Jane Doe"
    assert_equal users(:one), users(:two).mentions.sole.mentioner
  end

  test "the editor does not offer a user who cannot see the record" do
    users(:two).update!(role: :readonly)
    sign_in_as :one
    visit invoice_url(@invoice, tab: :comments)

    find("lexxy-editor [contenteditable]").send_keys "Over to @ja"

    assert_selector ".lexxy-prompt-menu__item--empty", text: "Nobody by that name can see this"
  end

  test "the bell counts a mention as it arrives, and opening it goes to the comment and marks it read" do
    sign_in_as :two
    visit invoice_url(@invoice)
    assert_no_selector "#unread_mentions .badge"

    perform_enqueued_jobs do
      Comment.create!(user: users(:one), commentable: @invoice,
        body: "<p>Over to #{ActionText::Attachment.from_attachable(users(:two)).to_html}</p>")
    end

    assert_selector "#unread_mentions .badge", text: "1"
    find("[aria-label='Mentions']").click
    click_on "mentioned you on"

    assert_selector "##{dom_id(@invoice, :comment_list)}", text: "@Jane Doe"
    assert_no_selector "#unread_mentions .badge"
  end

  test "the bell leads to every mention, read ones too, where a search finds one by its comment" do
    Comment.create!(user: users(:one), commentable: @invoice,
      body: "<p>The insurance has lapsed, #{ActionText::Attachment.from_attachable(users(:two)).to_html}</p>")
    Comment.create!(user: users(:one), commentable: @invoice,
      body: "<p>Paid in full, #{ActionText::Attachment.from_attachable(users(:two)).to_html}</p>")
    users(:two).mentions.each(&:read)
    sign_in_as :two
    visit invoice_url(@invoice)

    find("[aria-label='Mentions']").click
    click_on "See all"
    assert_text "Paid in full"

    fill_in "Search mentions...", with: "insurance"
    assert_no_text "Paid in full"
    click_on "The insurance has lapsed"

    assert_current_path invoice_path(@invoice), ignore_query: true
    assert_selector "##{dom_id(@invoice, :comment_list)}", text: "The insurance has lapsed"
  end
end
