require "test_helper"

class MentionsTest < ActionDispatch::IntegrationTest
  setup do
    @author, @record, @mentioned = users(:one), users(:two), users(:admin)
  end

  test "the editor offers the users who can see the record, by name" do
    users(:admin).update!(first_name: "Jane", last_name: "Doe")
    sign_in_as @author

    get mentions_users_path(on: signed(@record), filter: "jane")
    assert_response :success
    assert_includes response.body, "Jane Doe"
    assert_includes response.body, users(:admin).attachable_sgid
    assert_not_includes response.body, @record.email_address
  end

  test "the editor does not offer a user who cannot see the record, or one who has left" do
    users(:admin).update!(role: :readonly)
    @record.deactivate
    sign_in_as @author

    get mentions_users_path(on: signed(users(:one)))
    assert_response :success
    assert_not_includes response.body, users(:admin).email_address
    assert_not_includes response.body, @record.email_address
  end

  test "the editor offers nobody for a record the signed-in user cannot see" do
    @author.update!(role: :readonly)
    sign_in_as @author

    get mentions_users_path(on: signed(@record))
    assert_response :not_found
  end

  # The record commented on is a comment, the one model here whose page an auto
  # controller draws.
  test "the navbar shows a mention, and opening it marks it read and goes to the record" do
    record = Comment.create!(user: @author, commentable: @record, body: "The first word.")
    comment = Comment.create!(user: @author, commentable: record, body: "<p>Over to #{mention_of(@mentioned)}</p>")
    mention = @mentioned.mentions.sole
    sign_in_as @mentioned

    get comments_url
    assert_includes response.body, "mentioned you on"
    assert_match %r{Over to <span class="font-semibold text-primary">@#{Regexp.escape(@mentioned.name)}</span>}, response.body

    post mention_reading_path(mention)
    assert_redirected_to comment_url(record, tab: :comments, anchor: "comment_#{comment.id}")
    assert mention.reload.read?

    get comments_url
    assert_includes response.body, "No unread mentions."
  end

  test "nobody opens a mention that is not theirs" do
    Comment.create!(user: @author, commentable: @record, body: "<p>Over to #{mention_of(@mentioned)}</p>")
    sign_in_as @author

    post mention_reading_path(@mentioned.mentions.sole)
    assert_response :not_found
  end

  test "the mentions page lists a user's mentions newest first, read ones too, and nobody else's" do
    record = Comment.create!(user: @author, commentable: @record, body: "The first word.")
    first = Comment.create!(user: @author, commentable: record, body: "<p>Earlier, #{mention_of(@mentioned)}</p>")
    Comment.create!(user: @author, commentable: record, body: "<p>Later, #{mention_of(@mentioned)}</p>")
    Comment.create!(user: @author, commentable: record, body: "<p>Not yours, #{mention_of(users(:two))}</p>")
    earlier = @mentioned.mentions.find_by!(comment: first)
    earlier.read!
    earlier.update_columns(created_at: 1.day.ago)
    sign_in_as @mentioned

    get mentions_path
    assert_response :success
    assert_operator response.body.index("Later, <span"), :<, response.body.index("Earlier, <span")
    assert_not_includes response.body, "Not yours"

    get mentions_path(q: "later")
    assert_includes response.body, "Later, <span"
    assert_not_includes response.body, "Earlier, <span"
  end

  test "mark all read clears every unread mention" do
    2.times { Comment.create!(user: @author, commentable: @record, body: "<p>Over to #{mention_of(@mentioned)}</p>") }
    sign_in_as @mentioned

    post mentions_bulk_reading_path
    assert_redirected_to root_url
    assert_empty @mentioned.mentions.unread
    assert @mentioned.mentions.all? { |mention| mention.updated_at > mention.created_at }
  end

  private

  def signed(record)
    record.to_sgid(for: "mentions", expires_in: nil).to_s
  end

  def mention_of(user)
    ActionText::Attachment.from_attachable(user).to_html
  end
end
