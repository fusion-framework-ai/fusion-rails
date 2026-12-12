require "test_helper"

# The pane keeps one place for the reply the model is still writing, and marks each saved
# reply so that the page can tell when the streamed one has been saved.
class Fusion::Agent::Engagement::MessagesPartialTest < ActiveSupport::TestCase
  setup { @engagement = users(:craig).start_conversation! }

  test "the pane holds an empty place for the streamed reply, which a morph leaves alone" do
    place = pane.at_css("##{dom_id(@engagement, :streamed_reply)}")

    assert_equal "streamedReply", place["data-conversation-target"]
    assert place.has_attribute?("data-turbo-permanent")
    assert_empty place.children
  end

  test "a saved reply is marked as one, and what the person said is not" do
    said = @engagement.messages.create!(role: :user, content: "Hi")
    reply = @engagement.messages.create!(role: :assistant, content: "Hello, Craig.")

    html = pane

    assert_equal "reply", html.at_css("##{dom_id(reply)}")["data-conversation-target"]
    assert_nil html.at_css("##{dom_id(said)}")["data-conversation-target"]
  end

  private
    def dom_id(...) = ActionView::RecordIdentifier.dom_id(...)

    def pane
      Nokogiri::HTML5.fragment(
        ApplicationController.render(partial: "fusion/agent/engagements/messages", locals: { engagement: @engagement }))
    end
end
