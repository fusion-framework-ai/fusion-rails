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
end
