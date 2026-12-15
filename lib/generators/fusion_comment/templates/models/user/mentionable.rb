# A mention is the user, attached to the text of a comment as a file is.
module User::Mentionable
  extend ActiveSupport::Concern
  include ActionText::Attachable

  included do
    has_many :mentions, foreign_key: :mentionee_id, inverse_of: :mentionee, dependent: :destroy
  end

  def read_all_mentions! = mentions.unread.each(&:read!)
  def content_type = "application/vnd.actiontext.mention" # <lexxy-prompt name="mention">
  def to_attachable_partial_path = "users/mention"
  def attachable_plain_text_representation(caption = nil) = "@#{name}"
end
