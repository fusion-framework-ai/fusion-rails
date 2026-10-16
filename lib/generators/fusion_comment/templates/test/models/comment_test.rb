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
