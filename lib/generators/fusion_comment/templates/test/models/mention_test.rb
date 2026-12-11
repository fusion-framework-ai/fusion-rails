require "test_helper"

class MentionTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  setup do
    @author, @record, @mentioned = users(:one), users(:two), users(:admin)
  end

  test "a user mentioned in a comment gets a mention and an email" do
    assert_enqueued_emails 1 do
      comment = comment_mentioning(@mentioned)

      mention = @mentioned.mentions.sole
      assert_equal comment, mention.comment
      assert_equal @author, mention.mentioner
      assert_not mention.read?
    end
  end

  test "the text-only copy names the mentioned user" do
    @mentioned.update!(first_name: "Jane", last_name: "Doe")

    assert_equal "Over to @Jane Doe", comment_mentioning(@mentioned).plain_text_body
  end

  test "a user who cannot see the record is named in the comment and gets no mention" do
    @mentioned.update!(role: :readonly)

    assert_no_enqueued_emails do
      comment = comment_mentioning(@mentioned)

      assert_empty @mentioned.mentions
      assert_includes comment.plain_text_body, "@#{@mentioned.name}"
    end
  end

  test "a deactivated user gets no mention" do
    @mentioned.deactivate

    assert_empty comment_mentioning(@mentioned).mentions
  end

  test "a name added in an edit gets a mention, and a name removed keeps the one it had" do
    comment = comment_mentioning(@mentioned)

    comment.update!(body: "<p>Over to #{mention_of(@record)}</p>")

    assert_equal [ @mentioned, @record ].sort, comment.mentions.map(&:mentionee).sort
  end

  test "saving a comment again mentions nobody twice" do
    comment = comment_mentioning(@mentioned)

    assert_no_difference "Mention.count" do
      comment.update!(body: "<p>Still over to #{mention_of(@mentioned)}</p>")
    end
  end

  test "mentioning yourself tells nobody" do
    assert_no_enqueued_emails do
      comment_mentioning(@author)
    end

    assert @author.mentions.sole.read?
  end

  test "deleting a comment deletes its mentions" do
    comment_mentioning(@mentioned).destroy!

    assert_empty @mentioned.mentions
  end

  private

  def comment_mentioning(user)
    Comment.create!(user: @author, commentable: @record, body: "<p>Over to #{mention_of(user)}</p>")
  end

  def mention_of(user)
    ActionText::Attachment.from_attachable(user).to_html
  end
end
