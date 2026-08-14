require "test_helper"

class Fusion::Agent::Agents::BackgroundResearchAgentTest < ActiveSupport::TestCase
  # The search rides with_params, which replaces the client tool list wholesale — so
  # this agent's whole contract is search on, tools off. Statement in, briefing out.
  test "searches the web and declares no tools of its own" do
    assert Fusion::Agent::Agents::BackgroundResearchAgent.searches_the_web?
    assert_empty Fusion::Agent::Agents::BackgroundResearchAgent.registered_tools
  end
end
