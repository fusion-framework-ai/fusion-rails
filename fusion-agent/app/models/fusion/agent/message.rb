class Fusion::Agent::Message < Fusion::Agent::Record
  acts_as_message chat_class: "Fusion::Agent::Engagement", chat_foreign_key: "chat_id"

  has_many_attached :attachments

  # Content-less assistant rows (a tool-call request, a streaming placeholder) are
  # plumbing, not conversation — excluding them keeps blank bubbles out of the pane,
  # empty AGENT lines out of transcripts, and the waiting spinner honest while a
  # tool-opened turn runs.
  scope :user_facing, -> { where(role: %w[user assistant]).where.not(content: [ nil, "" ]).order(:created_at) }

  # The conversation is rendered by the engageable, so touch the engagement (which
  # touches the engageable) as messages are created and filled in, to re-broadcast.
  after_save_commit :touch_engagement

  # The first words the human says name the thread (Fusion::Agent::Engagement#entitle_from
  # is write-once, so later messages leave the title alone).
  after_create :entitle_engagement, if: :user?

  # The human's words move the conversation past any form still awaiting them. It belongs
  # here rather than with whoever composed the words, so that no future path can record a
  # user message and leave a form live forever. A form they resolved through its own
  # buttons is already accounted for by the time its words land.
  after_create_commit :withdraw_outstanding_proposals, if: :user?

  def user? = role.to_s == "user"
  def assistant? = role.to_s == "assistant"

  # The chat association is RubyLLM's name for what this library calls the
  # engagement — say it in the library's own vocabulary too, so a message and a
  # change proposal answer the same question the same way (renderer seams walk
  # record.engagement.engager without caring which record they hold).
  def engagement = chat

  # One bubble partial for both roles (it branches on role itself) — overriding the
  # gem's per-role path so the pane can render messages and change proposals as one
  # merged flow.
  def to_partial_path = "fusion/agent/messages/message"

  # A message with a provider file sends that (RubyLLM persists no provider-file
  # attachment of its own), or only its text once the provider has reaped the file.
  # A message whose attachments are all video sends only its
  # text: the attachment is the ledger's reference to the evidence — agents reach
  # footage through Fusion::Agent::VideoAnalyzable — and without this the gem would
  # download it to a tempfile and send it on every turn. Any other attachment mix is
  # handled by RubyLLM as usual.
  def extract_attachments
    return [] if provider_file? && provider_file_expired?
    return [ RubyLLM::Attachment.new(RubyLLM::UploadedFile.find(provider_file_id, provider: chat.provider.to_sym)) ] if provider_file?
    return [] if attachments.attached? && attachments.all? { |attachment| attachment.video? }

    super
  end

  # Guarded: an app installed before these columns existed has messages without them.
  def provider_file? = has_attribute?(:provider_file_id) && provider_file_id.present?
  def provider_file_expired? = provider_file_expires_at.present? && provider_file_expires_at <= 1.minute.from_now

  private
    def touch_engagement
      chat&.touch
    end

    def entitle_engagement
      chat&.entitle_from(content)
    end

    def withdraw_outstanding_proposals
      chat.change_proposals.live.each(&:withdraw!) if chat
    end
end
