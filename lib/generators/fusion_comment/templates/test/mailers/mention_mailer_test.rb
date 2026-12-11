require "test_helper"

class MentionMailerTest < ActionMailer::TestCase
  test "tells the mentioned user who wrote the comment, what it says and where it is" do
    users(:one).update!(first_name: "Jane", last_name: "Doe")
    mention = ActionText::Attachment.from_attachable(users(:admin)).to_html
    # The record commented on is a comment, the one model here whose page an auto
    # controller draws.
    record = Comment.create!(user: users(:one), commentable: users(:two), body: "The first word.")
    comment = Comment.create!(user: users(:one), commentable: record, body: "<p>Can you check this? #{mention}</p>")

    email = MentionMailer.mentioned(users(:admin).mentions.sole)

    assert_equal [ users(:admin).email_address ], email.to
    assert_equal "Jane Doe mentioned you in a comment", email.subject
    assert_includes email.text_part.body.to_s, "Can you check this?"
    assert_includes email.text_part.body.to_s, "/comments/#{record.id}?tab=comments#comment_#{comment.id}"
  end
end
