class Mention < ApplicationRecord
  belongs_to :source, polymorphic: true
  # A mention outlives the user who made it, as a comment outlives its author.
  belongs_to :mentioner, class_name: "User", optional: true
  belongs_to :mentionee, class_name: "User", inverse_of: :mentions

  scope :unread, -> { where(read_at: nil) }
  scope :newest_first, -> { order(created_at: :desc) }

  before_create :read, if: :self_mention?
  after_create_commit :notify_mentionee, unless: :self_mention?

  delegate :commentable, to: :source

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
