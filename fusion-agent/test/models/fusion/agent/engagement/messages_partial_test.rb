require "test_helper"

# The pane keeps one place for the reply the model is still writing, and marks each saved
# reply so that the page can tell when the streamed one has been saved.
class Fusion::Agent::Engagement::MessagesPartialTest < ActiveSupport::TestCase
  setup { @engagement = fusion_agent_engagements(:barrets_conversation) }

  test "the pane holds an empty place for the streamed reply, which a morph leaves alone" do
    place = pane.at_css("##{dom_id(@engagement, :streamed_reply)}")

    assert_equal "streamedReply", place["data-conversation-target"]
    assert place.has_attribute?("data-turbo-permanent")
    assert_empty place.children
  end

  test "a saved reply is marked as one, and what the person said is not" do
    html = pane

    assert_equal "reply", html.at_css("##{dom_id(fusion_agent_messages(:reply_after_the_tool))}")["data-conversation-target"]
    assert_nil html.at_css("##{dom_id(fusion_agent_messages(:barrets_question))}")["data-conversation-target"]
  end

  private
    def dom_id(...) = ActionView::RecordIdentifier.dom_id(...)

    def pane
      Nokogiri::HTML5.fragment(
        ApplicationController.render(partial: "fusion/agent/engagements/messages", locals: { engagement: @engagement }))
    end
end
