require "test_helper"

class CommentTest < ActiveSupport::TestCase
  setup do
    @comment = Comment.create!(user: users(:one), commentable: users(:two), body: "Looks right to me.")
  end

  test "the partial renders one comment as well as a collection" do
    assert_includes ApplicationController.render(@comment), "Looks right to me."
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

  test "editing a comment with no author leaves it with none" do
    users(:one).destroy!
    Current.user = users(:two)

    @comment.reload.update!(body: "Edited.")
    assert_nil @comment.reload.user
  ensure
    Current.reset
  end
end
