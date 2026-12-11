# A mention is the user, attached to the text of a comment as a file is.
module User::Mentionable
  extend ActiveSupport::Concern
  include ActionText::Attachable

  included do
    has_many :mentions, foreign_key: :mentionee_id, inverse_of: :mentionee, dependent: :destroy
  end

  # The name of the editor's prompt, <lexxy-prompt name="mention">, ends this type.
  def content_type
    "application/vnd.actiontext.mention"
  end

  def to_attachable_partial_path
    "users/mention"
  end

  def to_editor_content_attachment_partial_path
    to_attachable_partial_path
  end

  def attachable_plain_text_representation(caption = nil)
    "@#{name}"
  end
end
