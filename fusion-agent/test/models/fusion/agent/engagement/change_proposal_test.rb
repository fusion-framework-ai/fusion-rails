require "test_helper"
require "turbo/broadcastable/test_helper"

class Fusion::Agent::Engagement::ChangeProposalTest < ActiveSupport::TestCase
  include Turbo::Broadcastable::TestHelper

  setup do
    @user = users(:barret)
    @conversation = @user.start_conversation!
    @proposal = propose_new_person
  end

  test "live until the human resolves it — the proposing turn's own reply leaves it live" do
    assert @proposal.live?

    @conversation.messages.create!(role: :assistant, content: "The form is below — check the email.")
    assert @proposal.live?, "system words never resolve a form that awaits the human"

    @conversation.reply_to_agent!("Actually, leave it.")
    assert_not @proposal.reload.live?
    assert @proposal.withdrawn?, "moving on is recorded as its own outcome, not as a refusal"
  end

  # The rule lives on the message, not on whoever composed the words, so no path can
  # record a user message and leave a form awaiting a human who has moved on.
  test "any words from the user leave an outstanding form behind, however they were recorded" do
    @conversation.messages.create!(role: :user, content: "Something else entirely.")

    assert @proposal.reload.withdrawn?
  end

  test "two forms proposed in one turn stay live together" do
    second = propose_new_person

    assert @proposal.live?
    assert second.live?
    assert_equal [ @proposal, second ], @conversation.change_proposals.live.order(:created_at).to_a
  end

  test "each way of resolving a form records what became of it, and clears its card" do
    streams = capture_turbo_stream_broadcasts(@user) { @proposal.reject! }

    assert @proposal.rejected?
    assert_not @proposal.live?
    assert_equal ActionView::RecordIdentifier.dom_id(@proposal, :card), streams.sole["target"]
  end

  # A creation has no record to name when it is drafted, so its subject arrives with
  # the submission — and the sentence names it through the record_reference seam
  # (the default: the record's display name; apps with mentions render chips).
  test "a submitted creation names the record it made" do
    ringo = people(:ringo)

    @proposal.apply!(subject_id: ringo.id)

    assert @proposal.applied?
    assert_equal ringo, @proposal.subject
    assert_equal "I saved the new person Ringo Starr.", @proposal.outcome_message
  end

  # A change knows its subject from the outset, so it names it without waiting — and
  # its phrasing says a change was saved rather than a record created.
  test "a submitted change names the record it was drafted against" do
    ringo = people(:ringo)
    edit = @conversation.change_proposals.create!(src: "/people/#{ringo.id}/edit?inline=1",
      description: "the change to", proposing: :change, subject: ringo)

    assert_equal "the change to Ringo Starr", edit.phrase

    edit.apply!
    assert_equal "I saved the change to Ringo Starr.", edit.outcome_message
  end

  test "a refusal names what it is refusing" do
    @proposal.reject!

    assert_equal "Cancel that — don't apply the new person.", @proposal.outcome_message
  end

  test "a form the user walked away from speaks no words of its own" do
    @proposal.withdraw!

    assert_nil @proposal.outcome_message,
      "they said something else instead — those are the words in the conversation"
  end

  test "a submitted id that resolves to nothing cannot put a foreign record in the user's mouth" do
    @proposal.apply!(subject_id: people(:alice).id)

    assert_nil @proposal.subject, "a record outside the engager's tool scope does not resolve"
    assert_equal "I saved the new person.", @proposal.outcome_message

    @proposal.apply!(subject_id: "*")
    assert_nil @proposal.subject
  end

  test "replying leaves already-resolved proposals alone" do
    @proposal.reject!

    streams = capture_turbo_stream_broadcasts(@user) do
      @conversation.reply_to_agent!("And find Paul.")
    end

    assert_empty streams.select { |stream| stream["action"] == "remove" },
      "a form already resolved has no card to remove"
  end

  private
    def propose_new_person
      @conversation.change_proposals.create!(src: "/people/new?inline=1",
        description: "the new person", proposing: :creation, subject_type: "Person")
    end
end
