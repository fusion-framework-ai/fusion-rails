require "test_helper"

class Fusion::Agent::Agents::BackgroundResearchAgentTest < ActiveSupport::TestCase
  # Search on, tools off: statement in, briefing out. Nothing stops a searching
  # agent declaring tools now — this one simply has no use for any.
  test "searches the web and declares no tools of its own" do
    assert Fusion::Agent::Agents::BackgroundResearchAgent.searches_the_web?
    assert_empty Fusion::Agent::Agents::BackgroundResearchAgent.registered_tools
  end

  # "What is true now" needs a now: the model has no clock.
  test "every turn's prompt gives today's date" do
    travel_to Date.new(2026, 10, 22) do
      assert_equal "Today is October 22, 2026.",
        Fusion::Agent::Agents::BackgroundResearchAgent.turn_based_guidance(nil)
    end
  end
end
