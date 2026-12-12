require "test_helper"

# This gem's controllers call authorize!, so they must include
# FusionPolicy::Authorizable themselves: a host whose ApplicationController does not
# include it would otherwise raise NoMethodError on the chat page. The harness's
# ApplicationController includes nothing, like such a host.
class AuthorizableContractTest < ActiveSupport::TestCase
  test "every agent controller brings its own asking" do
    [ Fusion::Agent::EngagementsController,
      Fusion::Agent::Engagement::MessagesController,
      Fusion::Agent::Engagement::DictationsController,
      Fusion::Agent::Engagement::LiveDictationsController,
      Fusion::Agent::Engagement::FailureRetriesController,
      Fusion::Agent::McpController ].each do |controller|
      assert_includes controller.ancestors, FusionPolicy::Authorizable, controller.name
      assert controller.method_defined?(:authorize!, true), controller.name
    end
  end
end
