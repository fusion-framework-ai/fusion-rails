require "test_helper"

# The reply form offers dictation only in an application that names a model for it.
class Fusion::Agent::Engagement::ComposerPartialTest < ActiveSupport::TestCase
  setup { @engagement = users(:craig).start_conversation! }

  teardown { Fusion::Agent.dictation_model = nil }

  test "the reply form has no microphone until the application names a dictation model" do
    html = composer

    assert_includes html, %(data-conversation-target="input")
    assert_not_includes html, %(data-controller="dictation")
    assert_not_includes html, "data-dictation"
    assert_not_includes html, "Dictate"
    assert_includes html, "(Enter to send, Shift+Enter for a new line)"
    assert_not_includes text_of(html), "Space"
  end

  test "with a dictation model the reply form records, and uploads to the conversation's dictations" do
    Fusion::Agent.dictation_model = "scribe_v2"

    html = composer

    assert_includes html, %(data-controller="dictation")
    assert_includes html, %(data-dictation-live-value="false")
    assert_match %r{data-dictation-worklet-value="/assets/worklets/dictation_capture-\w+\.js"}, html
    assert_includes html, %(data-dictation-target="input")
    assert_includes html, %(aria-label="Dictate")
    assert_includes html, "Listening"
    assert_includes html, %(action="/agent/engagements/#{@engagement.id}/dictations")
    assert_not_includes html, "live_dictation"
    assert_includes html, %(id="dictations_fusion_agent_engagement_#{@engagement.id}")
    assert_includes html, "(Enter to send, Shift+Enter for a new line)"
    assert_includes text_of(html), "Hold Space"
  end

  test "with a realtime model the reply form asks for a socket, and uploads nothing" do
    Fusion::Agent.dictation_model = "scribe_v2_realtime"

    html = composer

    assert_includes html, %(data-dictation-live-value="true")
    assert_includes html, %(data-dictation-target="opening")
    assert_includes html, %(data-dictation-target="closing")
    assert_includes html, %(action="/agent/engagements/#{@engagement.id}/live_dictation")
    assert_not_includes html, %(action="/agent/engagements/#{@engagement.id}/dictations")
    assert_includes html, %(id="dictations_fusion_agent_engagement_#{@engagement.id}")
  end

  private
    def composer
      ApplicationController.render(partial: "fusion/agent/engagements/composer", locals: { engagement: @engagement })
    end

    def text_of(html) = Nokogiri::HTML5.fragment(html).text.squish
end
