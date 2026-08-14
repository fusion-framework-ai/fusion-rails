require "test_helper"

class Fusion::Agent::RecordTest < ActiveSupport::TestCase
  # The gem carries no tenancy (or any other host concern); what it carries is the
  # hook a host mixes its own through. Registering after the classes have loaded
  # still reaches them all — ActiveSupport replays load hooks — so the contract is
  # simply: every concrete record class announces itself.
  test "every record class runs the fusion_agent_record load hook for host extension" do
    announced = []
    ActiveSupport.on_load(:fusion_agent_record) { announced << self }

    [ Fusion::Agent::Engagement, Fusion::Agent::Message, Fusion::Agent::ToolCall,
      Fusion::Agent::LlmModel, Fusion::Agent::TokenSpend, Fusion::Agent::VideoAnalysis,
      Fusion::Agent::Engagement::Failure, Fusion::Agent::Engagement::Conclusion,
      Fusion::Agent::Engagement::ChangeProposal ].each do |record_class|
      assert_includes announced, record_class
    end
  end

  test "the job runs its own hook, and exposes record_failure for hosts to wrap" do
    announced = []
    ActiveSupport.on_load(:fusion_agent_job) { announced << self }

    assert_includes announced, Fusion::Agent::GenerateResponseJob
    assert Fusion::Agent::GenerateResponseJob.method_defined?(:record_failure)
  end
end
