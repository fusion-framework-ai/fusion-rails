require "test_helper"

class Fusion::Agent::FormProposalTest < ActiveSupport::TestCase
  setup do
    @user = users(:barret)
    @user.start_conversation!
  end

  test "a tool that drafts a record puts its form under the conversation" do
    assert_difference "Fusion::Agent::Engagement::ChangeProposal.count", 1 do
      assert_match(/form is below the conversation/, @user.new_person(name: "Paul McCartney")[:next])
    end
  end

  test "a draft too long for a form is refused" do
    assert_no_difference "Fusion::Agent::Engagement::ChangeProposal.count" do
      assert_raises(ArgumentError) { @user.new_person(name: "Paul " * 2_000) }
    end
  end
end
