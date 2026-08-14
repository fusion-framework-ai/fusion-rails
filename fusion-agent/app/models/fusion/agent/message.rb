class Fusion::Agent::Message < Fusion::Agent::Record
  include Fusion::Agent::TokenSpender

  # The model association is named llm_model to match Fusion::Agent::Engagement's — the gem
  # persists each message's model under the chat's association name.
  acts_as_message chat_class: "Fusion::Agent::Engagement", chat_foreign_key: "chat_id",
    tool_call_class: "Fusion::Agent::ToolCall", tool_calls_foreign_key: "message_id",
    model: :llm_model, model_class: "Fusion::Agent::LlmModel", model_foreign_key: "model_id"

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

  # The gem persists an assistant turn in two phases: an empty placeholder create,
  # then one save! that lands the token counts and the model together — the moment
  # the spend is known, and the commit this guard singles out.
  after_save_commit :record_spend,
    if: -> { assistant? && saved_change_to_input_tokens? && llm_model.present? }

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

  # A message whose attachments are all video sends only its text: the attachment is
  # the ledger's reference to the evidence — agents reach footage through tools
  # (Fusion::Agent::VideoAnalyzable) — and without this the gem would download it to a
  # tempfile and inline it base64 on every turn, hundreds of megabytes into a model
  # that cannot accept it. Any other attachment mix flows exactly as the gem intends.
  def extract_content
    return super unless attachments.attached? && attachments.all? { |attachment| attachment.video? }

    content
  end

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

    def record_spend
      record_token_spend!(provider: llm_model.provider, model: llm_model.model_id,
        cost_center: chat&.cost_center,
        input_tokens: input_tokens, output_tokens: output_tokens,
        cached_tokens: cached_tokens, cache_creation_tokens: cache_creation_tokens,
        thinking_tokens: thinking_tokens)
    end
end
