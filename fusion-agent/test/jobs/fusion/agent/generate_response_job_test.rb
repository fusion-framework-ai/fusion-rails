require "test_helper"

# The job is the turn's safety net: whatever the turn raises lands on the engagement
# as a failure the pane can show, and nothing retries a non-idempotent turn.
class Fusion::Agent::GenerateResponseJobTest < ActiveJob::TestCase
  # A turn that breaks before it reaches a provider: the opening tool call runs
  # first, so a tool that raises is a failed turn with no HTTP behind it.
  class BrokenTool < Fusion::Agent::Tool
    description "Breaks"

    def execute = raise("the provider is on fire")
  end

  class BrokenOpeningAgent < Fusion::Agent::Base
    has_role "You open with a broken tool"
    uses_tool BrokenTool
  end

  class SerializedAgent < Fusion::Agent::Base
    has_role "You run ffmpeg"
    limits_concurrency key: "video-pipeline"
  end

  test "a turn that raises is recorded on the engagement as a failure, and the job is discarded" do
    engagement = users(:craig).engage_agent!(BrokenOpeningAgent,
      opening_with_tool_call: BrokenOpeningAgent.tool_names.first)

    assert_nothing_raised { Fusion::Agent::GenerateResponseJob.perform_now(engagement) }

    failure = engagement.failures.last
    assert_equal "RuntimeError", failure.error_class
    assert_equal "the provider is on fire", failure.error_message
  end

  test "an engagement destroyed before the job runs has nowhere to record, and the job still ends quietly" do
    engagement = users(:craig).engage_agent!(ChatAgent)
    Fusion::Agent::GenerateResponseJob.perform_later(engagement)
    engagement.destroy

    assert_nothing_raised { perform_enqueued_jobs }
  end

  test "turns of one engagement serialize on the engagement by default" do
    engagement = users(:craig).engage_agent!(ChatAgent)

    key = Fusion::Agent::GenerateResponseJob.new(engagement).concurrency_key

    assert_includes key, engagement.id
  end

  test "an agent that limits concurrency serializes all its turns under its own key" do
    engagement = users(:craig).engage_agent!(SerializedAgent)

    key = Fusion::Agent::GenerateResponseJob.new(engagement).concurrency_key

    assert_includes key, "video-pipeline"
    assert_not_includes key, engagement.id
  end
end
