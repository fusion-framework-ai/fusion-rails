module Fusion::Agent::Engagable
  extend ActiveSupport::Concern
  include RecordTools

  def self.provided_tool_specs = RecordTools.provided_tool_specs

  included do
    # Ordered by creation, so `last` is the newest: the ids are uuids, and on them
    # alone `last` would answer at random once there is more than one.
    has_many :agent_engagements, -> { order(:created_at) },
      class_name: "Fusion::Agent::Engagement", as: :engager, dependent: :destroy
  end

  # Engage an agent: create the engagement and, almost always, open with a message —
  # the user's words (a question, an instruction, a briefing). The agent answers
  # asynchronously; pass `and_await_response: true` when you are a machine caller that
  # needs the answer before returning (read it with `agent_response` — nil if the LLM
  # failed; the failure is recorded on the engagement and never raises into your turn).
  # Always returns the engagement. Pass `model:` (a RubyLLM model id) to override the
  # agent's own choice; sub-engagements pass their parent's model_id.
  #
  # `opening_with_tool_call:` names one of the agent's declared tools to execute
  # deterministically as the conversation's first act — before the model's first
  # completion, so its first words arrive already grounded in the result. The
  # instruction persists on the engagement (the turn runs later, in a job), and a
  # name the agent never declared raises here, not there.
  def engage_agent!(agent_class, with_message: nil, with: [], opening_with_tool_call: nil,
                    and_await_response: false, model: nil)
    if opening_with_tool_call && agent_class.tool_names.exclude?(opening_with_tool_call.to_s)
      raise ArgumentError, "#{agent_class.name} declares no #{opening_with_tool_call} tool"
    end

    # RubyLLM resolves the model when the row is created, and its own default may
    # differ from the app's.
    engagement = agent_engagements.create!(agent_type: agent_class.name,
      opening_tool_call: opening_with_tool_call,
      model: model || agent_class.model || Fusion::Agent.default_model)
    if with_message.present?
      if and_await_response
        engagement.add_message(role: :user, content: with_message, attachments: with.presence)
        engagement.generate_agent_response
      else
        engagement.reply_to_agent!(with_message, with: with)
      end
    end
    engagement
  end

  # Engage an agent and hand back what it wrote — engage_agent!'s synchronous half, for
  # a caller that cannot carry on without the reply. Returns nil when the agent produced
  # nothing: the LLM failed, the failure is recorded on the engagement, and nothing
  # raises into the caller's turn.
  #
  # Callers that only need the answer take this instead of engaging and then reaching
  # into the engagement for it — see Fusion::Agent::Tool on why a tool surface never reads as
  # run-then-fetch.
  #
  # What comes back is Fusion::Agent::Engagement#agent_output — the agent's work as the agent
  # defines it, so an agent declaring output_edited_by hands back edited text. Its own
  # engagement still holds the raw version; look there for what the agent actually said.
  #
  # `agent` takes the class, or the name of one.
  def engage_agent_and_return_agent_output(agent:, with_message:, with: [], model: nil)
    engage_agent!(Fusion::Agent::Base.agent_class_for(agent), with_message: with_message,
      with: with, and_await_response: true, model: model).agent_output
  end

  def last_agent_engagement
    agent_engagements.last
  end

  # The engager reacts to a completed turn — the conversational flow's seam for landing
  # results in domain records (tool-driven flows use tools instead). A no-op by design;
  # conversational engagers override it. Fires after every generated response.
  def after_agent_turn(engagement)
  end

  # The engager reacts to a turn that left the conversation settled — the seam for work
  # only worth doing on a finished result, rather than on every turn towards one. Fires
  # after each conclusion, not only the first: a reply retracts a conclusion
  # (Fusion::Agent::Engagement#reply_to_agent!), so a conversation that carries on arrives here
  # again when it settles again.
  def after_conclusion(engagement)
  end

  # Conversational engagers make the turn's own thread current for its duration;
  # everything else just runs the turn.
  def with_conversation(_engagement) = yield

  # Conversation audience: who may read and reply to conversations engaging this
  # record. Viewing a conversation follows viewing its engager by default — an
  # engager whose conversations are more private than itself (a User, whose record
  # is admin-visible but whose chats are their own) overrides.
  def conversation_visible_to?(user) = visible_to?(user)
  def conversation_editable_by?(user) = editable_by?(user)
end
