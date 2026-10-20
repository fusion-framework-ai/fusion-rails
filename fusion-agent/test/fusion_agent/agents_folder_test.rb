require "test_helper"

class AgentsFolderTest < ActiveSupport::TestCase
  test "an app's agents load from app/agents" do
    assert_equal Fusion::Agent::Base, ApplicationAgent.superclass
  end

  test "an app's tools load from app/agents/tools without a Tools:: prefix" do
    assert_equal Fusion::Agent::Tool, WeatherTool.superclass
    assert_not defined?(Tools)
  end
end
