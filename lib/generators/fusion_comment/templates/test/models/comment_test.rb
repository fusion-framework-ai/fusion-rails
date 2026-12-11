require "test_helper"

class CommentTest < ActiveSupport::TestCase
  setup do
    @comment = Comment.create!(user: users(:one), commentable: users(:two), body: "Looks right to me.")
  end

  test "the partial renders one comment as well as a collection" do
    assert_includes ApplicationController.render(@comment), "Looks right to me."
    assert_includes ApplicationController.render(@comment), "less than a minute ago"
    assert_includes ApplicationController.render([ @comment ]), "Looks right to me."
  end

  test "a person's comments are theirs" do
    assert_equal [ @comment ], users(:one).comments
  end

  test "a deleted user's comments stay, with no author" do
    users(:one).destroy!

    assert_nil @comment.reload.user
    assert_includes ApplicationController.render(@comment), "Deleted user"
  end

  test "a deactivated user's comments stay theirs, marked as from a former user" do
    users(:one).deactivate

    assert_equal users(:one), @comment.reload.user
    assert_includes ApplicationController.render(@comment), "(former user)"
  end

  test "editing a comment with no author leaves it with none" do
    users(:one).destroy!
    Current.user = users(:two)

    @comment.reload.update!(body: "Edited.")
    assert_nil @comment.reload.user
  ensure
    Current.reset
  end

  test "a comment needs a body" do
    assert_not Comment.new(user: users(:one), commentable: users(:two), body: " ").valid?
  end

  test "Markdown, as an agent or an API client writes it, is stored as HTML" do
    comment = Comment.create!(user: users(:one), commentable: users(:two), body: "**Agreed.** Send it.")

    assert_includes comment.body.to_s, "<strong>Agreed.</strong>"
    assert_equal "Agreed. Send it.", comment.plain_text_body
  end

  test "HTML, as the editor writes it, is stored as it is" do
    comment = Comment.create!(user: users(:one), commentable: users(:two), body: "<p>Sent *today*.</p>")

    assert_equal "Sent *today*.", comment.plain_text_body
  end

  test "the text-only copy follows an edit" do
    @comment.update!(body: "<p>Changed my mind.</p>")

    assert_equal "Changed my mind.", @comment.reload.plain_text_body
    assert_equal [ @comment ], Comment.where("plain_text_body LIKE ?", "%my mind%")
  end

  test "a comment carries a file, up to the size limit" do
    file = ActiveStorage::Blob.create_and_upload!(io: StringIO.new("Total,100\n"), filename: "totals.csv", content_type: "text/csv")
    body = "<p>The totals.</p>#{ActionText::Attachment.from_attachable(file).to_html}"

    comment = Comment.create!(user: users(:one), commentable: users(:two), body: body)
    assert_equal [ file ], comment.files
    assert_includes ApplicationController.render(comment), "totals.csv"

    limit = Rails.configuration.fusion_comment.max_attachment_size
    Rails.configuration.fusion_comment.max_attachment_size = 5
    assert_not Comment.new(user: users(:one), commentable: users(:two), body: body).valid?
  ensure
    Rails.configuration.fusion_comment.max_attachment_size = limit if limit
  end

  test "only the author edits a comment, and the author or an admin deletes it" do
    assert @comment.editable_by?(users(:one))
    assert_not @comment.editable_by?(users(:two))
    assert_not @comment.editable_by?(users(:admin))

    assert @comment.destroyable_by?(users(:one))
    assert_not @comment.destroyable_by?(users(:two))
    assert @comment.destroyable_by?(users(:admin))
  end

  test "a comment changed after it was posted says so" do
    assert_not @comment.edited?
    travel 1.minute
    @comment.update!(body: "Changed.")
    assert @comment.edited?
  end

  test "a record's conversation lists its comments, and says when there are none" do
    html = ApplicationController.render(partial: "comments/collection",
      locals: { parent: users(:two), records: [ @comment ], model: Comment, attribute_names: [], pagination: { current_page: 1, has_prev: false, has_next: false } })
    assert_includes html, "Looks right to me."
    assert_includes html, "No comments yet."
  end
end
