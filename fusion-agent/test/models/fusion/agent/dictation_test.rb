require "test_helper"

# A dictation is one request to the transcription provider, charged to the cost center
# of the conversation it is dictated into. ElevenLabs' HTTP is stubbed.
class Fusion::Agent::DictationTest < ActiveSupport::TestCase
  include WebMock::API

  SPEECH_TO_TEXT = "https://api.elevenlabs.io/v1/speech-to-text"

  setup do
    Fusion::Agent.dictation_model = "scribe_v2"
    @engagement = users(:craig).start_conversation!
  end

  teardown { Fusion::Agent.dictation_model = nil }

  test "the recording comes back as its text" do
    stub_transcription text: " Which invoices has Acme been issued? "

    assert_equal "Which invoices has Acme been issued?", dictation.text
    assert_requested(:post, SPEECH_TO_TEXT) do |request|
      request.headers["Xi-Api-Key"].present? &&
        request.body.include?("scribe_v2") && request.body.include?("audio/webm") &&
        request.body.match?(/name="tag_audio_events"\s+false/)
    end
  end

  test "the spend is a usage row owned by the conversation's cost center" do
    stub_transcription text: "Hello.", audio_duration_secs: 2.5

    dictation.text

    usage = RubyLLM::ActiveRecord::Usage.where(operation: "transcription").sole
    assert_equal workspaces(:fusion), usage.owner
    assert_equal "scribe_v2", usage.model
    assert_equal 2.5, usage.audio_seconds
  end

  test "silence is no text" do
    stub_transcription text: nil

    assert_equal "", dictation.text
  end

  test "a recording over the limit is refused before anything is sent" do
    error = assert_raises(Fusion::Agent::Dictation::TooLong) do
      dictation(size: Fusion::Agent::Dictation::MAXIMUM_SIZE + 1).text
    end

    assert_match(/too long/, error.message)
    assert_not_requested :post, SPEECH_TO_TEXT
  end

  test "a provider's refusal is raised to the caller" do
    stub_request(:post, SPEECH_TO_TEXT).to_return(status: 401, body: { detail: { message: "Invalid API key" } }.to_json,
      headers: { "Content-Type" => "application/json" })

    assert_raises(RubyLLM::Error) { dictation.text }
  end

  private
    def dictation(size: nil)
      audio = ActionDispatch::Http::UploadedFile.new(tempfile: file_fixture("tiny.webm").open,
        filename: "dictation.webm", type: "audio/webm")
      audio.define_singleton_method(:size) { size } if size
      Fusion::Agent::Dictation.new(audio, engagement: @engagement)
    end

    def stub_transcription(text:, audio_duration_secs: 1.0)
      stub_request(:post, SPEECH_TO_TEXT).to_return(status: 200, headers: { "Content-Type" => "application/json" },
        body: { language_code: "eng", text: text, audio_duration_secs: audio_duration_secs, words: [] }.to_json)
    end
end
