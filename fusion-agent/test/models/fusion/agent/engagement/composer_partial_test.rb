require "test_helper"

# The reply form offers dictation only in an application that names a model for it.
class Fusion::Agent::Engagement::ComposerPartialTest < ActiveSupport::TestCase
  setup { @engagement = users(:craig).start_conversation! }

  teardown { Fusion::Agent.dictation_model = nil }

  test "the reply form has no microphone until the application names a dictation model" do
    html = composer

    assert_includes html, %(data-conversation-target="input")
    assert_not_includes html, "dictation"
    assert_includes html, "(Enter to send, Shift+Enter for a new line)"
  end

  test "with a dictation model the reply form records, and uploads to the conversation's dictations" do
    Fusion::Agent.dictation_model = "scribe_v2"

    html = composer

    assert_includes html, %(data-controller="dictation")
    assert_includes html, %(data-dictation-target="input")
    assert_includes html, %(aria-label="Dictate")
    assert_includes html, %(action="/agent/engagements/#{@engagement.id}/dictations")
    assert_includes html, %(id="dictations_fusion_agent_engagement_#{@engagement.id}")
    assert_includes html, "hold Space to dictate"
  end

  private
    def composer
      ApplicationController.render(partial: "fusion/agent/engagements/composer", locals: { engagement: @engagement })
    end
end
