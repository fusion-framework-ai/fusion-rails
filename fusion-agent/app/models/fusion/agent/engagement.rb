class Fusion::Agent::Engagement < Fusion::Agent::Record
  # An engagement can itself engage agents: machine-to-machine runs persist as
  # sub-engagements under the turn that triggered them (their engager is this record).
  include Fusion::Agent::Engagable

  acts_as_chat message_class: "Fusion::Agent::Message", messages_foreign_key: "chat_id"

  belongs_to :engager, polymorphic: true, touch: true

  # Stamped at creation so a cost centre's spend is one query over RubyLLM's usage
  # rows (Fusion::Agent::Spend). From the root engager: Fusion::Agent.cost_center_for
  # expects the app's record, and a sub-engagement's engager is an engagement.
  belongs_to :cost_center, polymorphic: true, optional: true
  before_create { self.cost_center ||= Fusion::Agent.cost_center_for(root_engager) }

  # Prepended: RubyLLM resolves the model in its own before_save, and writes its
  # whole catalogue into the registry table if it finds the table empty first.
  before_save :ensure_model_registry, prepend: true, if: :new_record?

  # The pane renders a thread, so the thread broadcasts it — on the engager's
  # stream (one subscription covers whichever pane the page shows; Turbo ignores
  # targets absent from the DOM). Guarded on data, not instance state: message
  # touches arrive on freshly loaded instances.
  after_update_commit :broadcast_conversation, if: -> { engager.try(:conversation_thread?, self) }

  # Tool calls belong to the assistant message that requested them; surface them
  # directly off the engagement for convenience.
  has_many :ruby_llm_tool_calls, through: :messages

  has_many :failures, class_name: "Fusion::Agent::Engagement::Failure", dependent: :destroy
  has_many :change_proposals, class_name: "Fusion::Agent::Engagement::ChangeProposal", dependent: :destroy
  has_one :conclusion, class_name: "Fusion::Agent::Engagement::Conclusion", dependent: :destroy

  # A human-facing turn that ends without any reply text — nothing for the pane to
  # show, so without intervention the waiting spinner never resolves.
  class EmptyReplyError < StandardError; end

  # RubyLLM wraps a failed request to the provider in RubyLLM::ConnectionError, and
  # its own refusals (a key not configured, a model the catalogue lacks) are plain
  # StandardErrors. Faraday's errors and the timeouts are kept for requests RubyLLM
  # doesn't make.
  TURN_ERRORS = [ RubyLLM::Error, Faraday::Error, Timeout::Error, Errno::ETIMEDOUT,
                  RubyLLM::ConfigurationError, RubyLLM::ModelNotFoundError, RubyLLM::ModelRegistryError,
                  RubyLLM::CancelledError, RubyLLM::PendingToolCallsError ].freeze

  # How many turns past the agent's expected_turns before the budget is enforced in
  # code — turn_based_guidance steers the agent to conclude at the budget; this is the brake.
  TURN_BUDGET_GRACE = 2

  TITLE_LIMIT = 80

  # The thread's stored title: the first user message's words, truncated — written
  # once, upgradeable later (an agent-written summary) without changing readers.
  def entitle_from(content)
    update!(title: content.truncate(TITLE_LIMIT)) if title.blank? && content.present?
  end

  def agent_class
    agent_type.constantize
  end

  # A sub-engagement is a machine-to-machine run — its engager is the engagement
  # whose turn triggered it, and no human reads its thread.
  def sub_engagement? = engager.is_a?(Fusion::Agent::Engagement)

  def root_engager
    root = engager
    root = root.engager while root.is_a?(Fusion::Agent::Engagement)
    root
  end

  # A sub-engagement's engager is an engagement with no policy of its own — its
  # audience recurses to the root conversation's.
  def conversation_visible_to?(user) = engager.conversation_visible_to?(user)
  def conversation_editable_by?(user) = engager.conversation_editable_by?(user)

  # The user's next turn in the conversation: record their words; the agent answers
  # asynchronously (controllers call this — the answer arrives via broadcast). Their words
  # also leave behind any form still awaiting them, which Fusion::Agent::Message records as it is
  # created, so every path that speaks for the user does it.
  # Replying retracts a conclusion. Concluding is a declaration that the agent has what
  # it needs, and the person carrying on is the plainest evidence it was wrong — so
  # whatever the engager built on the conclusion stands down until the agent says so again.
  def reply_to_agent!(content, with: [])
    conclusion&.destroy
    # Not add_message or ask_later: since RubyLLM 2.2 both build the whole chat
    # (provider, key check, every attachment downloaded) in the request, for the
    # job to build again.
    message = messages.create!(role: :user, content: content)
    persist_content(message, with) if with.present?
    request_briefing(content)
    generate_agent_response_later
  end

  # The agent's latest response in this conversation — assistant messages only, so nil
  # when an awaited turn failed.
  def agent_response
    messages.where(role: :assistant).order(:created_at).last
  end

  # What this agent produced, as the agent defines it. An agent declaring
  # output_edited_by has its work edited before anyone reads it, so the editor belongs
  # here — in the one method every reader calls — rather than inside one convenience
  # method. It lived there first, and a consumer that landed its result by reading
  # agent_response directly silently stopped being edited at all.
  #
  # Engaging the editor is not free, so it happens once: a rerun finds the editing
  # sub-engagement this one already has. An editor that fails costs nothing — the
  # agent's own work comes back instead, since losing a turn to a failed tidy-up would
  # be a poor trade.
  #
  # Being cut off mid-document is one of the ways it fails, and the only one that does
  # not look like failure: a clipped edit is present, well-formed and wrong, and it used
  # to be preferred over the finished work it was clipping. A whole finished document
  # was replaced by 823 characters ending mid-sentence that way.
  def agent_output
    written = agent_response&.content
    editor = agent_class.output_editor
    return written if editor.nil? || written.blank?

    edit = agent_engagements.find_by(agent_type: editor.name) ||
      engage_agent!(editor, with_message: written, and_await_response: true, model: model_id)
    return written if edit.truncated?
    edit.agent_response&.content.presence || written
  end

  # The model stopped because it ran out of budget, not because it had finished — it
  # spent every token it was given (Fusion::Agent::Base.max_tokens_per_turn). Read from the
  # column: building RubyLLM's message would download every attachment.
  def truncated?
    agent_response&.finish_reason.to_s == "max_tokens"
  end

  # What this conversation's machinery is doing right now, derived from the ledger
  # and never from timestamps — a state read off "which write hasn't happened yet"
  # cannot go stale, because the panes re-broadcast on exactly the writes that
  # change the answer (every message and sub-engagement touches its way up to the
  # engager). Checked deepest-first, matching the pipeline's own order:
  #
  #   :polishing   the writer's editor is composing (a sub-engagement of the writer)
  #   :drafting    a writer is composing (an unanswered sub-engagement of this turn)
  #   :researching a tool call awaits its result — the research tool runs a whole
  #                sub-engagement, so this is the half-minute phase; instant tools
  #                pend too briefly for the pane's fade-in to ever show it
  #   :thinking    the newest visible message is the human's, so a reply is due
  #
  # nil when settled. The async opening briefing (a searching sub-engagement) is
  # excluded: it races the first reply without blocking anything a human awaits.
  #
  # Signals expire after ACTIVITY_WINDOW — the one legitimate timestamp in the
  # derivation, and it bounds liveness, not completion: a process killed mid-turn
  # (a deploy, a dev restart) writes neither an answer nor a failure, so its
  # silence has to stop counting on its own. A failure counts as an ending too.
  # Each phase's clock starts at its own record's creation, so the window only
  # needs to outlast the longest single completion — minutes, not a whole turn.
  # (A genuinely longer tool run can exceed it; its display clearing early is
  # cosmetic — the landing write restores the truth.)
  ACTIVITY_WINDOW = 3.minutes

  def current_activity
    # A turn that broke is not a turn still running. Without this the :thinking branch
    # below keeps answering for the rest of the window — the person's message is still
    # the last one said — so the pane would show its error and a waiting spinner at once,
    # and everything else reading this (agents_working?, and every indicator built on
    # it) would go on claiming work was in flight for three minutes after it stopped.
    return if failed_turn

    cutoff = ACTIVITY_WINDOW.ago
    children = agent_engagements.reject { |sub| sub.agent_class.searches_the_web? }
    return :polishing if children.any? { |sub| sub.agent_engagements.any? { |edit| still_composing?(edit, cutoff) } }
    return :drafting if children.any? { |sub| still_composing?(sub, cutoff) }
    return :researching if ruby_llm_tool_calls.where(result_id: nil).where(created_at: cutoff..).exists?
    return :thinking if (last = messages.user_facing.last)&.user? && last.created_at > cutoff
    nil
  end

  # The researched background for this conversation — what the declared researcher
  # (Fusion::Agent::Base.briefed_by) came back with; nil until it has answered. The first
  # turn runs unbriefed by design: a reflection needs no research, and a turn must
  # never wait on the researcher's job.
  def briefing
    return unless (researcher = agent_class.briefing_agent)
    agent_engagements.find_by(agent_type: researcher.name)&.agent_response&.content.presence
  end

  # The agent's turn: generate its response to the conversation so far, notify the
  # engager, enforce the turn budget. `_later` schedules it; the job calls the bang,
  # which raises on LLM error so the job's discard records the failure the pane then
  # shows. The non-bang twin serves awaited machine turns (engage_agent!
  # and_await_response: true): it records the same failure and never raises into the
  # caller's own turn; the caller sees a nil agent_response.
  def generate_agent_response_later
    Fusion::Agent::GenerateResponseJob.perform_later(self)
  end

  # A failed turn tried again.
  def retry_turn_later
    generate_agent_response_later
  end

  def generate_agent_response!
    # For the turn's duration this thread is "the conversation" — proposals land
    # here and the empty-reply guard protects this thread, newest or not.
    engager.with_conversation(self) do
      sweep_dead_turn
      apply_agent
      perform_opening_tool_call
      complete_reply
      retry_unheard_first_reply
      ensure_visible_reply
    end
    finish_turn
  end

  def generate_agent_response
    generate_agent_response!
  rescue *TURN_ERRORS => error
    record_failure(error)
    nil
  end

  # Everything that follows a reply.
  def finish_turn
    engager.after_agent_turn(self)
    # The summary is shown to the user on the conversation page — keep it user-facing.
    if past_turn_budget?
      conclude!(summary: "We've reached this conversation's length limit.")
    end
    # Settled: the agent said so through its tool, or the budget said so just above.
    # Deliberately here rather than in conclude!, which is also how an engager's own
    # domain events record themselves — those run no agent turn, and shouldn't pay
    # for work that only a settled conversation earns.
    engager.after_conclusion(self) if concluded?
    # The turn may have changed the engager after the last message commit — one
    # final touch re-broadcasts the pane with the engager's post-turn state.
    touch
  end

  # The conversation's end is a decision, not a derived state — the user could always
  # say more, so a party (the agent, the budget, the user) has to declare it over. The
  # Conclusion record carries when and why. It is a declaration, not a lock: the UI
  # stops soliciting replies, but nothing prevents the user continuing — turns
  # alternate, so the conversation can't run away without them.
  def concluded?
    conclusion.present?
  end

  def conclude!(summary: nil)
    create_conclusion!(summary: summary) unless concluded?
  end

  # The hard stop turn_based_guidance's steering can't guarantee: past the grace, the turn
  # itself concludes the engagement (generate_agent_response! checks after responding).
  # Agents without a turn estimate never hit it.
  def past_turn_budget?
    agent_class.expected_turns.present? &&
      turns_taken >= agent_class.expected_turns + TURN_BUDGET_GRACE
  end

  # Turns taken so far — the assistant messages in this engagement. The shared count for
  # pacing (turn_based_guidance) and the "how long" progress indicator.
  def turns_taken
    messages.where(role: :assistant).count
  end

  def self.spend_for(cost_center) = Fusion::Agent::Spend.of(where(cost_center: cost_center))

  # The engagement as a plain-text transcript for another agent to read: the human-visible
  # exchange labelled USER / AGENT. System rows are excluded — apply_agent rewrites them
  # every turn, so they are prompt plumbing, not context. Callers supply any domain
  # context themselves.
  # The exchange as a reader would see it, opening line included. The opener is shown
  # rather than stored (Fusion::Agent::Base#opening_message_for), so without it a transcript
  # begins with the person answering a question that appears nowhere — and whoever
  # reads it, a writer or the agent itself, has to guess what was asked.
  def transcript
    opener = agent_class.opening_message_for(engager)
    rows = messages.user_facing.map do |message|
      "#{message.user? ? "USER" : "AGENT"}: #{message.content}"
    end
    rows.unshift("AGENT: #{opener}") if opener.present? && rows.any?
    rows.join("\n\n")
  end

  # Record a failed turn. The conversation is where the person is looking when a turn
  # breaks, so it is where they are told — but by the pane, reading this row, rather than
  # by the agent apologising in its own voice. An apology written as a message would be a
  # real assistant message: it would spend a turn of the budget, join the transcript that
  # writer agents read, and come back to the model next turn as words it never said. The
  # touch is what the message's own commit used to do — re-broadcast the pane, so the
  # error appears where the spinner was.
  def record_failure(error)
    failures.create!(error_class: error.class.name, error_message: error.message)
    touch
  end

  # The turn that broke: a failure recorded after the last thing the conversation said,
  # and not yet retried. Read off the ledger like current_activity, so a retry that lands
  # a reply clears it with nothing having to mark it resolved. Dated from the engagement
  # itself when nobody has spoken yet — a first turn can fail before any visible message
  # exists, and that is exactly when silence is least explicable.
  def failed_turn
    failures.where(retried_at: nil)
      .where(created_at: (messages.user_facing.maximum(:created_at) || created_at)..)
      .order(:created_at).last
  end

  def failed? = failed_turn.present?

  private
    def broadcast_conversation
      # Morph (not replace) so the pane updates in place and keeps its scroll. Rendered
      # in a job: one request can save an engagement several times, and the page needs
      # only the last rendering.
      broadcast_action_later_to engager, action: :replace, attributes: { method: :morph },
        target: ActionView::RecordIdentifier.dom_id(self, :conversation),
        **engager.conversation_partial(self)
    end

    # Only a person's conversation shows its reply as the model writes it, and only in
    # prose: an answer to a schema is JSON, and nothing to read until it is whole.
    def complete_reply
      if engager.try(:conversation) == self && agent_class.answer_schema.nil?
        streamed = Fusion::Agent::StreamedReply.new(self)
        complete { |chunk| streamed << chunk }
      else
        complete
      end
    end

    # The first reply decides whether the person trusts the agent, and its one rare
    # failure mode — a model losing the thread and answering as if they had not
    # spoken — ignores instructions by definition, so no prompt can be its guard.
    # The reply is judged instead (Fusion::Agent::Agents::ResponsivenessJudgeAgent), and a
    # miss is regenerated once. Tool-bearing replies are exempt: tools have side
    # effects a retry would run twice. A failed judge keeps the original — a poor
    # first impression beats a lost turn — and later turns are never judged, because
    # conversational context makes this failure mode vanish after the first exchange.
    def retry_unheard_first_reply
      return unless engager.try(:conversation) == self
      return unless messages.where(role: :assistant).count == 1

      reply = agent_response
      return if reply.nil? || reply.content.blank? || ruby_llm_tool_calls.any?
      question = messages.user_facing.detect(&:user?)
      return if question.nil?

      return unless first_reply_verdict(question, reply) == "no"

      reply.destroy
      # RubyLLM's memoised chat still holds the destroyed reply, which would make
      # the turn look complete. Not reload: that would replace the engager instance
      # whose current conversation this is.
      messages.reset
      to_llm.messages = messages.to_a
      complete_reply
    end

    # On the conversation's model, which has just proved it has credentials.
    # nil when the judge failed.
    def first_reply_verdict(question, reply)
      judge = engage_agent!(Fusion::Agent::Agents::ResponsivenessJudgeAgent, and_await_response: true,
        model: model_id, with_message: "THE PERSON SAID:\n#{question.content}\n\n" \
          "THE REPLY:\n#{reply.content}\n\n" \
          "Does the reply engage with what they said?")
      verdict_from(judge.agent_response)
    end

    # "yes", "no", or nil. A judge that ignored its schema and answered in prose is
    # read by its first word.
    def verdict_from(answer)
      return if answer.nil?

      parsed = answer.parsed
      return unless parsed.is_a?(Hash) && parsed["verdict"]

      parsed["verdict"].to_s.strip.downcase.start_with?("no") ? "no" : "yes"
    rescue JSON::ParserError
      answer.content.to_s.strip.downcase.start_with?("no") ? "no" : "yes"
    end

    # A turn shown in a conversation pane must end in text the pane can render — an
    # assistant message that is tool-calls-only is filtered from user_facing, so the
    # user would watch the waiting spinner forever. Raising makes it a failed turn:
    # the job's discard net records it and apologises visibly. Machine engagements
    # (whose engager has no conversation, or a different one) are exempt — a
    # tool-only closing turn is a legitimate way for them to land results.
    def ensure_visible_reply
      return unless engager.try(:conversation) == self

      # An empty reply must not outlive its turn, failed or not: left in place, every
      # later completion resends it as an empty text block the API rejects, poisoning
      # the conversation for good — invisibly, since the pane filters it. A turn can
      # end visible and still leave one behind (sign-off text riding the tool-call
      # message, then an empty post-tool completion), so the sweep runs on every turn,
      # not only failed ones.
      messages.where(role: :assistant, content: [ nil, "" ]).where.missing(:ruby_llm_tool_calls).destroy_all
      return unless messages.user_facing.last&.user?

      raise EmptyReplyError, "the model ended its turn without any reply text"
    end

    # The conversation's deterministic first act (engage_agent! opening_with_tool_call:):
    # execute the named tool through the same instance the agent declares, and record
    # the genuine call and result in the ledger — before the model's first completion,
    # so its first words arrive already grounded. Guarded by the ledger itself: once
    # any tool call exists, the opening has happened (a crashed job retries past it).
    def perform_opening_tool_call
      return if opening_tool_call.blank? || ruby_llm_tool_calls.any?

      tool = agent_class.tools_for(engager).find { |candidate| candidate.name == opening_tool_call }
      call = RubyLLM::ToolCall.new(id: "call_#{SecureRandom.hex(12)}", name: tool.name, arguments: {})
      # A savepoint: a tool that raises must not leave a request the next turn would
      # have to answer.
      transaction(requires_new: true) do
        add_message(role: :assistant, content: "", tool_calls: { call.id => call })
        content, attachments = RubyLLM::Tool.split_result(tool.execute)
        add_message(role: :tool, tool_call_id: call.id, content: content, attachments: attachments)
      end
    end

    # A turn killed between requesting a tool and its result leaves an unanswered
    # request, and the provider refuses every completion after it. A request older
    # than the newest user message is a dead turn's: a newer one is this turn's own,
    # and Fusion::Agent::GenerateResponseJob serializes turns per engagement. The
    # results that did land go too, or they would dangle.
    def sweep_dead_turn
      spoken = messages.user_facing.where(role: :user).maximum(:created_at)
      return if spoken.nil?

      unanswered = RubyLLM::ActiveRecord::ToolCall.where(message_type: Fusion::Agent::Message.polymorphic_name, result_id: nil)
      messages.where(role: :assistant).where(created_at: ...spoken)
        .where(id: unanswered.select(:message_id)).find_each do |request|
        request.ruby_llm_tool_calls.filter_map(&:result).each(&:destroy)
        request.destroy
      end
    end

    # Runs every turn: tools are attached in memory, not persisted. One
    # with_instructions call: RubyLLM syncs the whole thread on each, and rewrites a
    # single system row only when it changes.
    def apply_agent
      # Provider tools accumulate, and apply_agent may run twice on one instance.
      with_provider_tools(nil)
      agent_class.ruby_llm_agent.new(chat: self, engagement: self)
      with_max_output_tokens(agent_class.output_token_limit)
    end

    def ensure_model_registry = Fusion::Agent.ensure_model_registry

    # Still being worked on: no answer yet, no failure recorded, and recent enough
    # that the working process is plausibly alive.
    def still_composing?(engagement, cutoff)
      engagement.agent_response.nil? && engagement.failures.none? && engagement.created_at > cutoff
    end

    # The briefing's trigger: what the user just said goes to the declared researcher,
    # in its own engagement and its own job, racing this engagement's reply rather
    # than delaying it. One briefing per conversation — the guard is the ledger
    # itself, so the first statement is the one researched.
    def request_briefing(statement)
      researcher = agent_class.briefing_agent
      return if researcher.nil? || agent_engagements.exists?(agent_type: researcher.name)
      engage_agent!(researcher, with_message: statement, model: model_id)
    end
end
