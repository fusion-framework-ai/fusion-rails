require "test_helper"

class Fusion::Agent::Agents::BackgroundResearchAgentTest < ActiveSupport::TestCase
  # Search on, tools off: statement in, briefing out. Nothing stops a searching
  # agent declaring tools now — this one simply has no use for any.
  test "searches the web and declares no tools of its own" do
    assert Fusion::Agent::Agents::BackgroundResearchAgent.searches_the_web?
    assert_empty Fusion::Agent::Agents::BackgroundResearchAgent.registered_tools
  end
end
