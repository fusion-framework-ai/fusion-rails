require "test_helper"

class CommentsTest < ActionDispatch::IntegrationTest
  test "the comments page lists only the signed-in person's comments" do
    Comment.create!(user: users(:one), commentable: users(:two), body: "Mine to read.")
    Comment.create!(user: users(:two), commentable: users(:one), body: "Someone else's.")
    sign_in_as users(:one)

    get comments_url
    assert_response :success
    assert_includes response.body, "Mine to read."
    assert_not_includes response.body, "Someone else's."
  end
end
