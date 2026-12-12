require "test_helper"

# A live dictation gives the browser a socket address that works once, and records what
# the browser says it sent. ElevenLabs' HTTP is stubbed.
class Fusion::Agent::LiveDictationTest < ActiveSupport::TestCase
  include WebMock::API

  TOKEN = "https://api.elevenlabs.io/v1/single-use-token/realtime_scribe?max_session_duration_seconds=300"

  setup do
    Fusion::Agent.dictation_model = "scribe_v2_realtime"
    @live_dictation = Fusion::Agent::LiveDictation.new(engagement: users(:craig).start_conversation!)
  end

  teardown { Fusion::Agent.dictation_model = nil }

  test "a realtime model is a live dictation, and any other is not" do
    assert Fusion::Agent.live_dictation?

    Fusion::Agent.dictation_model = "scribe_v2"
    assert_not Fusion::Agent.live_dictation?

    Fusion::Agent.dictation_model = nil
    assert_not Fusion::Agent.live_dictation?
  end

  test "the socket address carries a token made with the provider's key, and not the key" do
    stub_request(:post, TOKEN).to_return(status: 200, body: { token: "sutkn_once" }.to_json)

    address = URI.parse(@live_dictation.socket_url)

    assert_equal "wss://api.elevenlabs.io/v1/speech-to-text/realtime", "#{address.scheme}://#{address.host}#{address.path}"
    assert_equal({ "commit_strategy" => "manual", "model_id" => "scribe_v2_realtime", "token" => "sutkn_once" },
      Rack::Utils.parse_query(address.query))
    assert_requested(:post, TOKEN) { |request| request.headers["Xi-Api-Key"] == RubyLLM.config.elevenlabs_api_key }
    assert_not_includes address.to_s, RubyLLM.config.elevenlabs_api_key
  end

  test "a provider that gives no token is a refusal" do
    stub_request(:post, TOKEN).to_return(status: 401, body: { detail: { message: "Invalid API key" } }.to_json)

    error = assert_raises(Fusion::Agent::LiveDictation::Refused) { @live_dictation.socket_url }

    assert_match(/HTTP 401/, error.message)
  end

  test "the spend is a usage row owned by the conversation's cost center" do
    @live_dictation.record(seconds: "4.3")

    usage = RubyLLM::ActiveRecord::Usage.where(operation: "transcription").sole
    assert_equal workspaces(:fusion), usage.owner
    assert_equal "elevenlabs", usage.provider
    assert_equal "scribe_v2_realtime", usage.model
    assert_equal 4.3, usage.audio_seconds
    assert_predicate usage.total_cost, :positive?
  end

  test "no more is recorded than the longest session the provider allows" do
    @live_dictation.record(seconds: "86400")

    assert_equal 300, RubyLLM::ActiveRecord::Usage.where(operation: "transcription").sole.audio_seconds
  end
end
