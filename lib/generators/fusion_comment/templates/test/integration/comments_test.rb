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

  test "a comment names its author by name" do
    users(:one).update!(first_name: "Jane", last_name: "Doe")
    comment = Comment.create!(user: users(:one), commentable: users(:two), body: "Sent to the client.")

    html = ApplicationController.render(partial: "comments/comment", locals: { comment: comment })

    assert_includes html, "Jane Doe"
    assert_not_includes html, users(:one).email_address
  end
end
