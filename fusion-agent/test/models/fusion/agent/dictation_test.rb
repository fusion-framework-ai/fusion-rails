require "test_helper"
require "fusion_agent/testing"

# A dictation is one request to the transcription provider, charged to the cost center
# of the conversation it is dictated into. ElevenLabs' answers are recorded ones.
class Fusion::Agent::DictationTest < ActiveSupport::TestCase
  include WebMock::API

  SPEECH_TO_TEXT = "https://api.elevenlabs.io/v1/speech-to-text"

  setup do
    Fusion::Agent.dictation_model = "scribe_v2"
    @engagement = users(:craig).start_conversation!
  end

  teardown { Fusion::Agent.dictation_model = nil }

  test "the recording comes back as its text" do
    VCR.use_cassette("dictation/question") do
      assert_equal "Which invoices has Acme been issued?", dictation.text
    end

    assert_requested(:post, SPEECH_TO_TEXT) do |request|
      request.headers["Xi-Api-Key"].present? &&
        request.body.include?("scribe_v2") && request.body.include?("audio/webm") &&
        request.body.match?(/name="tag_audio_events"\s+false/)
    end
  end

  test "the spend is a usage row owned by the conversation's cost center" do
    VCR.use_cassette("dictation/question") { dictation.text }

    usage = RubyLLM::ActiveRecord::Usage.where(operation: "transcription").sole
    assert_equal workspaces(:fusion), usage.owner
    assert_equal "scribe_v2", usage.model
    assert_in_delta 2.16, usage.audio_seconds, 0.01, "the length the provider gave for the recording"
  end

  test "the text is trimmed of the space around it" do
    script_dictation("  Which invoices has Acme been issued? ") do
      assert_equal "Which invoices has Acme been issued?", dictation.text
    end
  end

  test "silence is no text" do
    VCR.use_cassette("dictation/silence") do
      assert_equal "", dictation(file_fixture("silence.webm").open).text
    end
  end

  test "a recording over the limit is refused before anything is sent" do
    # Stretched to its length without a byte written, so the file costs the disk nothing.
    recording = Tempfile.new([ "dictation", ".webm" ])
    recording.truncate(Fusion::Agent::Dictation::MAXIMUM_SIZE + 1)

    error = assert_raises(Fusion::Agent::Dictation::TooLong) { dictation(recording).text }

    assert_match(/too long/, error.message)
    assert_not_requested :post, SPEECH_TO_TEXT
  end

  # Recorded with a key the provider does not know.
  test "a provider's refusal is raised to the caller" do
    VCR.use_cassette("dictation/refused") do
      assert_raises(RubyLLM::Error) { dictation.text }
    end
  end

  private
    def dictation(recording = file_fixture("question.webm").open)
      audio = ActionDispatch::Http::UploadedFile.new(tempfile: recording, filename: "dictation.webm", type: "audio/webm")
      Fusion::Agent::Dictation.new(audio, engagement: @engagement)
    end
end
