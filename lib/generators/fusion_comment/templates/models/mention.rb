class Mention < ApplicationRecord
  belongs_to :comment
  # A mention outlives the user who made it, as a comment outlives its author.
  belongs_to :mentioner, class_name: "User", optional: true
  belongs_to :mentionee, class_name: "User", inverse_of: :mentions

  scope :unread, -> { where(read_at: nil) }
  scope :newest_first, -> { order(created_at: :desc) }

  before_create :read, if: :self_mention?
  after_create_commit :notify_mentionee, unless: :self_mention?

  delegate :commentable, to: :comment
  delegate :name, to: :mentioner, prefix: true, allow_nil: true
  delegate :email_address, to: :mentionee, prefix: true

  # A user sees the mentions of them, and nobody else's.
  policy do
    owned_through :mentions
    visible_to :owner
  end

  # The bell shows unread mentions only, so this index is where a read one is found again.
  # The index's search reads the columns of what is included, so it finds a mention
  # by the text of its comment and by who made it.
  has_auto_controller scope: -> { Current.user.mentions.newest_first }, only: %i[ index ], sidebar: false,
    includes: [ :mentioner, { comment: [ :commentable, :rich_text_body ] } ]

  def self_mention?
    mentioner == mentionee
  end

  def read
    self.read_at ||= Time.current
    save! if persisted?
  end

  def read?
    read_at.present?
  end

  private

  def notify_mentionee
    broadcast_replace_later_to mentionee, :mentions, target: "unread_mentions", partial: "mentions/unread", locals: { user: mentionee }
    MentionMailer.mentioned(self).deliver_later
  end
end
