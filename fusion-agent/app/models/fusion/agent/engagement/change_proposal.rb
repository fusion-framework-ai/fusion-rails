# A form the agent put in front of the user — the pending half of the ratification
# gate, persisted the moment the agent proposes (Fusion::Agent::Conversational#propose_agent_form)
# so the conversation carries it: live, it re-renders on refresh as the form itself;
# resolved, it renders as the transcript's "System proposed …" line.
#
# It records what it is about (subject), what it proposes about it (proposing), and how
# the human resolved it (outcome). Acceptance is still the user submitting the resource's
# own form, a domain write on the record and in its change log; what is recorded here is
# that it happened.
#
# A change knows its subject when it is drafted. A creation cannot — the record has no id
# until the form is submitted — so its subject arrives with the resolution, which is the
# whole reason the conversation can name what it just created. One reference either way,
# filled at whichever moment the record exists.
#
# Recording the outcome makes liveness a fact rather than an inference about message
# ordering, and lets a refusal be told apart from the user simply moving on — which the
# agent's rules distinguish in prose.
class Fusion::Agent::Engagement::ChangeProposal < Fusion::Agent::Record
  belongs_to :engagement, class_name: "Fusion::Agent::Engagement"

  # Set at drafting for a change, at resolution for a creation. The type is known either
  # way, and is what resolves a submission's id to the right model.
  belongs_to :subject, polymorphic: true, optional: true

  # Prefixed: an unprefixed change? would read against both fusion-change's Change and
  # ActiveModel's changed?.
  enum :proposing, { creation: "creation", change: "change" }, prefix: true

  # How the human resolved it: they submitted the form, they used its Cancel, or they said
  # something else entirely and left it behind.
  enum :outcome, { applied: "applied", rejected: "rejected", withdrawn: "withdrawn" }

  scope :live, -> { where(outcome: nil) }

  # One partial for both faces (form when live, transcript line when resolved), so
  # the pane can render proposals and messages as one merged flow.
  def to_partial_path = "fusion/agent/engagements/change_proposal"

  def live? = outcome.nil?

  # The three ways a form stops awaiting the human. Each records what became of it and
  # clears its card from the page, so no caller has to remember both halves; the
  # transcript line arrives with the pane's next morph.
  #
  # A submission reports which record it created, resolved through the app's tool scope
  # exactly as the find tools are — the id came from the browser, so it buys no reach the
  # user does not already have, and anything that doesn't resolve leaves the subject unset.
  def apply!(subject_id: nil)
    resolved_as! :applied, subject: submitted_subject(subject_id)
  end

  def reject! = resolved_as!(:rejected)
  def withdraw! = resolved_as!(:withdrawn)

  # What the proposal is, in words, naming its subject once there is one: "the new project"
  # while the record is still hypothetical, "the new project @[Project:… Alpha]" after the form
  # made it, "the change to @[Person:… Ringo Starr]" for a change, which knows its subject from
  # the start. The description carries only the phrasing, so the record is named from the
  # reference and identity lives in one place.
  def phrase
    subject ? "#{description} #{Fusion::Agent.record_reference.call(subject)}" : description
  end

  # The words a resolution speaks as the user. They are domain phrases, not view strings:
  # the agent's rules read "I saved …" as the user reporting a submission, and
  # AgentMessagesHelper styles the line by matching it. A form the user walked away from
  # speaks nothing — they said their own words instead.
  def outcome_message
    if applied?
      "I saved #{phrase}."
    elsif rejected?
      "Cancel that — don't apply #{phrase}."
    end
  end

  # Clear this form's card from the page.
  def broadcast_removal
    broadcast_remove_to engagement.engager,
      target: ActionView::RecordIdentifier.dom_id(self, :card)
  end

  private
    def resolved_as!(outcome, subject: self.subject)
      update!(outcome:, subject:)
      broadcast_removal
    end

    def submitted_subject(subject_id)
      return subject if subject_id.blank? || subject_type.blank?
      klass = subject_type.safe_constantize
      return subject unless klass.is_a?(Class) && klass < ApplicationRecord
      Fusion::Agent.default_tool_scope.call(engagement.engager, klass).find_by(id: subject_id) || subject
    end
end
