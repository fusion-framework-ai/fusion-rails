require "test_helper"

# A record that engages an agent without conversing has no pane and takes no reply:
# its engagement renders as the exchange, to read.
class Fusion::Agent::Engagement::EngagementPartialTest < ActiveSupport::TestCase
  test "an engagement of a record that does not converse renders its exchange" do
    person = people(:ringo)
    engagement = person.agent_engagements.create!(agent_type: "ChatAgent")
    engagement.messages.create!(role: :assistant, content: "The scenes are listed.")

    html = ApplicationController.render(partial: "fusion/agent/engagements/engagement", locals: { engagement: engagement })

    assert_includes html, "The scenes are listed."
    assert_not_includes html, %(data-controller="conversation")
  end
end
