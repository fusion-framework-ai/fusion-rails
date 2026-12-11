# frozen_string_literal: true

require "test_helper"
require "fusion_agent/testing"

# A scripted dictation runs everything but the transcription model. VCR stays on with
# no cassette, so a request that reached the network would fail.
class FusionAgent::ScriptedDictationTest < ActiveSupport::TestCase
  setup do
    Fusion::Agent.dictation_model = "scribe_v2"
    @engagement = users(:craig).start_conversation!
  end

  teardown { Fusion::Agent.dictation_model = nil }

  test "the dictation's text is the scripted one" do
    script_dictation("Which invoices has Acme been issued?") do
      assert_equal "Which invoices has Acme been issued?", dictation.text
    end
  end

  test "a script that nothing was dictated under fails the test" do
    error = assert_raises(Minitest::Assertion) { script_dictation("Never said.") { } }

    assert_match(/never used/, error.message)
  end

  test "the script ends with its block" do
    script_dictation("Said once.") { dictation.text }

    assert_raises(VCR::Errors::UnhandledHTTPRequestError) { dictation.text }
  end

  private
    def dictation
      audio = ActionDispatch::Http::UploadedFile.new(tempfile: file_fixture("tiny.webm").open,
        filename: "dictation.webm", type: "audio/webm")
      Fusion::Agent::Dictation.new(audio, engagement: @engagement)
    end
end
