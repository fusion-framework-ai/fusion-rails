# frozen_string_literal: true

require "test_helper"
require "fusion_agent/testing"
require "socket"

# A scripted dictation runs everything but the transcription model. VCR stays on with
# no cassette, so a request that reached the network would fail.
class FusionAgent::ScriptedDictationTest < ActiveSupport::TestCase
  # What a browser is to the scripted socket: a place to write to, and an address.
  Browser = Struct.new(:io, :url) do
    def write(data) = io.write(data)
  end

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

  test "a live dictation's socket is the application's own, and asking for it uses the script" do
    Fusion::Agent.dictation_model = "scribe_v2_realtime"

    script_dictation("Said live.") do
      assert_equal "ws://www.example.com/fusion_agent/scripted_dictation?scripted=true", live_dictation.socket_url
    end
    assert Rails.application.routes.routes.any? { |route| route.path.spec.to_s.start_with?("/fusion_agent/scripted_dictation") }
  end

  test "a live dictation's script ends with its block" do
    Fusion::Agent.dictation_model = "scribe_v2_realtime"
    script_dictation("Said once.") { live_dictation.socket_url }

    assert_raises(VCR::Errors::UnhandledHTTPRequestError) { live_dictation.socket_url }
  end

  test "the scripted socket answers as the provider does: some words on hearing audio, all of them at the end" do
    script_dictation("Which invoices has Acme been issued?") do
      live_dictation_over_a_socket do |driver, messages|
        assert_equal "session_started", messages.pop(timeout: 5)["message_type"]

        driver.text({ message_type: "input_audio_chunk", audio_base_64: "AAAA", commit: false }.to_json)
        assert_equal({ "message_type" => "partial_transcript", "text" => "Which invoices has" }, messages.pop(timeout: 5))

        driver.text({ message_type: "input_audio_chunk", audio_base_64: "AAAA", commit: true }.to_json)
        assert_equal({ "message_type" => "committed_transcript", "text" => "Which invoices has Acme been issued?" },
          messages.pop(timeout: 5))
      end
    end
  end

  private
    def dictation
      audio = ActionDispatch::Http::UploadedFile.new(tempfile: file_fixture("tiny.webm").open,
        filename: "dictation.webm", type: "audio/webm")
      Fusion::Agent::Dictation.new(audio, engagement: @engagement)
    end

    def live_dictation
      Fusion::Agent::LiveDictation.new(engagement: @engagement)
    end

    # No web server runs here, so the test is the browser at one end of a pair of
    # sockets and hands the scripted socket the other, as a server's hijack would.
    def live_dictation_over_a_socket
      Fusion::Agent.dictation_model = "scribe_v2_realtime"
      near, far = UNIXSocket.pair
      driver = WebSocket::Driver.client(Browser.new(near, live_dictation.socket_url))
      messages = Queue.new
      driver.on(:message) { |event| messages << JSON.parse(event.data) }
      driver.start

      assert_equal(-1, FusionAgent::Testing::ScriptedDictation::Socket.call(upgrade_request(far)).first)
      reader = Thread.new do
        loop { driver.parse(near.readpartial(4096)) }
      rescue EOFError, IOError
        nil
      end
      yield driver, messages
    ensure
      near&.close
      reader&.join(5)
    end

    # The browser's opening request, as Rack would hand it to the application.
    def upgrade_request(io)
      request_line, *headers = io.readpartial(4096).lines(chomp: true).reject(&:empty?)
      headers.to_h { |header| header.split(": ", 2) }
        .transform_keys { |name| "HTTP_#{name.upcase.tr("-", "_")}" }
        .merge("REQUEST_METHOD" => "GET", "REQUEST_URI" => request_line.split[1], "rack.hijack" => -> { io })
    end
end
