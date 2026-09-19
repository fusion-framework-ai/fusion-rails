require "test_helper"

# The host's whole video surface is one call, analyze_video!, and the analysis is an
# engagement: the footage goes up to the provider's Files API once, the reply comes
# back on the agent's schema, frames the reply asks for are pinned, and a failure is
# recorded on the engagement. RubyLLM's Gemini calls are stubbed; ffmpeg is real.
class Fusion::Agent::VideoAnalyzableTest < ActiveSupport::TestCase
  include WebMock::API

  GEMINI = "https://generativelanguage.googleapis.com"
  START_URL = "#{GEMINI}/upload/v1beta/files"
  SESSION_URL = "#{GEMINI}/upload/v1beta/files?upload_id=session-1"
  FILE_URL = "#{GEMINI}/v1beta/files/abc123"
  GENERATE_URL = "#{GEMINI}/v1beta/models/gemini-3.1-pro-preview:generateContent"

  class SceneAgent < Fusion::Agent::VideoAnalysisAgent
    has_role "You narrate footage"
    answers_with_schema({ type: "object", properties: { scenes: { type: "array", items: { type: "object",
      properties: { title: { type: "string" }, screenshot_at_seconds: { type: [ "number", "null" ] } } } } } })
    analyses_at_least 1.second
  end

  class StrictSceneAgent < SceneAgent
    analyses_at_least 1.hour
  end

  # A video source quacking like an Active Storage attachment.
  class FixtureVideo
    attr_reader :checksum

    def initialize(path, checksum: "sha-of-tiny") = (@path, @checksum = path, checksum)
    def download(&block) = block.call(File.binread(@path))
    def filename = File.basename(@path)
  end

  setup do
    skip "ffmpeg is not installed" unless Fusion::Agent::VideoAnalysisAgent::Ffmpeg.available?
    @person = people(:ringo)
    @video = FixtureVideo.new(file_fixture("tiny.webm"))
    stub_gemini_upload
    stub_gemini_reply(scenes: [ { "title" => "Opening", "screenshot_at_seconds" => 1 },
                                 { "title" => "Middle", "screenshot_at_seconds" => nil } ])
  end

  test "an analysis is an engagement: the footage goes up once, the reply comes back on the schema" do
    analysis = @person.analyze_video!(SceneAgent, video: @video)

    assert_equal @person, analysis.engager
    assert_equal "Opening", analysis.agent_response.parsed.dig("scenes", 0, "title")
    request = analysis.messages.where(role: :user).sole
    assert_equal "files/abc123", request.provider_file_id
    assert_operator request.provider_file_expires_at, :>, 1.day.from_now
    assert_match(/exactly 2 seconds long/, request.content)
    assert_requested(:post, START_URL) { |req| req.headers["X-Goog-Upload-Header-Content-Type"] == "video/mp4" }
    assert_requested(:post, SESSION_URL, times: 1) do |req|
      req.headers["X-Goog-Upload-Command"] == "upload, finalize" && req.body.start_with?("\x00\x00\x00".b)
    end
    assert_requested(:post, GENERATE_URL) do |req|
      body = JSON.parse(req.body)
      parts = body["contents"].first["parts"]
      parts.any? { |part| (part["file_data"] || part["fileData"])&.values&.include?(FILE_URL) } &&
        (body.dig("generationConfig", "responseJsonSchema") || body.dig("generation_config", "response_json_schema")).present?
    end
  end

  test "frames the reply asks for are pinned to the collection and stamped into the reply" do
    analysis = @person.analyze_video!(SceneAgent, video: @video, pinning_screenshots_to: @person.screenshots)

    key = "#{analysis.id}-1.0"
    assert_equal [ "#{key}.jpg" ], @person.screenshots.map { |shot| shot.filename.to_s }
    assert_equal "screenshot:#{key}", analysis.agent_response.parsed.dig("scenes", 0, "screenshot")
    assert_nil analysis.agent_response.parsed.dig("scenes", 1, "screenshot")
  end

  test "the next analysis reuses a live upload rather than uploading again" do
    @person.analyze_video!(SceneAgent, video: @video)

    second = @person.analyze_video!(SceneAgent, video: @video)

    assert_equal "files/abc123", second.messages.where(role: :user).sole.provider_file_id
    assert_requested(:post, SESSION_URL, times: 1)
    assert_requested(:get, FILE_URL, at_least_times: 2)
  end

  test "other footage is uploaded afresh, and a lookup that fails means upload" do
    retries = RubyLLM.config.max_retries
    @person.analyze_video!(SceneAgent, video: @video)

    other = @person.analyze_video!(SceneAgent, video: FixtureVideo.new(file_fixture("tiny.webm"), checksum: "sha-of-other"))
    assert_equal "sha-of-other", other.messages.where(role: :user).sole.provider_file_source
    assert_requested(:post, SESSION_URL, times: 2)

    stub_request(:get, FILE_URL).to_timeout.then.to_return(status: 200, body: gemini_file.to_json,
      headers: { "Content-Type" => "application/json" })
    RubyLLM.config.max_retries = 0
    after_blip = @person.analyze_video!(SceneAgent, video: @video)
    assert_equal "files/abc123", after_blip.messages.where(role: :user).sole.provider_file_id
    assert_requested(:post, SESSION_URL, times: 3)
  ensure
    RubyLLM.config.max_retries = retries
  end

  test "an upload the provider never expires is reused too" do
    first = @person.analyze_video!(SceneAgent, video: @video)
    first.messages.where(role: :user).sole.update!(provider_file_expires_at: nil)

    second = @person.analyze_video!(SceneAgent, video: @video)

    assert_equal "files/abc123", second.messages.where(role: :user).sole.provider_file_id
    assert_requested(:post, SESSION_URL, times: 1)
  end

  test "a reply the provider blocked is the engagement's failure" do
    stub_request(:post, GENERATE_URL).to_return(status: 200, headers: { "Content-Type" => "application/json" },
      body: { "candidates" => [ { "content" => { "parts" => [], "role" => "model" }, "finishReason" => "SAFETY" } ],
              "usageMetadata" => { "promptTokenCount" => 10, "candidatesTokenCount" => 0 } }.to_json)

    analysis = @person.analyze_video!(SceneAgent, video: @video)

    assert_nil analysis.agent_response
    assert_match(/no analysis/, analysis.failures.sole.error_message)
  end

  test "a frame offset that is not a number is skipped, and the analysis stands" do
    stub_gemini_reply(scenes: [ { "title" => "Odd", "screenshot_at_seconds" => "0:42" },
                                 { "title" => "Fine", "screenshot_at_seconds" => 1.5 } ])

    analysis = @person.analyze_video!(SceneAgent, video: @video, pinning_screenshots_to: @person.screenshots)

    assert_equal 1, @person.screenshots.size
    assert_nil analysis.agent_response.parsed.dig("scenes", 0, "screenshot")
    assert_equal "screenshot:#{analysis.id}-1.5", analysis.agent_response.parsed.dig("scenes", 1, "screenshot")
  end

  test "an analysis is titled for its recording, not for the message the footage rides in" do
    analysis = @person.analyze_video!(SceneAgent, video: @video)

    assert_equal "tiny.webm", analysis.title
  end

  test "a recording the agent refuses is recorded on the engagement, and raised" do
    error = assert_raises(Fusion::Agent::VideoAnalysisAgent::VideoTooShortError) do
      @person.analyze_video!(StrictSceneAgent, video: @video)
    end

    analysis = @person.agent_engagements.sole
    assert_match(/too short/, error.message)
    assert_equal "Fusion::Agent::VideoAnalysisAgent::VideoTooShortError", analysis.failures.sole.error_class
    assert_not_requested(:post, START_URL)
  end

  test "the upload streams from disk: the request body is the file, never a string of it" do
    streamed = nil
    stub_request(:post, SESSION_URL).with { |req| streamed = req.body; true }
      .to_return(status: 200, headers: { "Content-Type" => "application/json" },
        body: { "file" => { "name" => "files/abc123", "state" => "ACTIVE", "uri" => FILE_URL, "mimeType" => "video/mp4" } }.to_json)

    @person.analyze_video!(SceneAgent, video: @video)

    assert_operator streamed.bytesize, :>, 1_000, "the downsampled footage went up"
  end

  test "without a Gemini key the analysis fails on the engagement, before any request" do
    key = RubyLLM.config.gemini_api_key
    RubyLLM.config.gemini_api_key = nil

    analysis = @person.analyze_video!(SceneAgent, video: @video)

    assert_equal "RubyLLM::ConfigurationError", analysis.failures.sole.error_class
    assert_not_requested(:post, START_URL)
  ensure
    RubyLLM.config.gemini_api_key = key
  end

  test "an upload the provider refuses is the engagement's failure, not the caller's" do
    stub_request(:post, START_URL).to_return(status: 429, body: { error: { message: "slow down" } }.to_json,
      headers: { "Content-Type" => "application/json" })
    retries = RubyLLM.config.max_retries
    RubyLLM.config.max_retries = 0

    analysis = @person.analyze_video!(SceneAgent, video: @video)

    assert_nil analysis.agent_response
    assert_equal "Faraday::TooManyRequestsError", analysis.failures.sole.error_class
  ensure
    RubyLLM.config.max_retries = retries
  end

  test "a reply that is not the schema's JSON is the engagement's failure" do
    stub_request(:post, GENERATE_URL).to_return(status: 200, headers: { "Content-Type" => "application/json" },
      body: { "candidates" => [ { "content" => { "parts" => [ { "text" => %({"scenes": [{"title": "Ope) } ], "role" => "model" },
                                  "finishReason" => "MAX_TOKENS" } ],
              "usageMetadata" => { "promptTokenCount" => 10, "candidatesTokenCount" => 5 } }.to_json)

    analysis = @person.analyze_video!(SceneAgent, video: @video, pinning_screenshots_to: @person.screenshots)

    assert_match(/not the analysis schema's JSON/, analysis.failures.sole.error_message)
    assert_nil analysis.agent_response, "a clipped reply is no analysis"
    assert_empty @person.screenshots
  end

  test "footage ffmpeg cannot downsample is the agent's own refusal, recorded and raised" do
    replacing(:downsample, with: ->(*) { raise Fusion::Agent::VideoAnalysisAgent::Ffmpeg::Error, "libx264 refused the frame size" }) do
      error = assert_raises(Fusion::Agent::VideoAnalysisAgent::TerminalError) { @person.analyze_video!(SceneAgent, video: @video) }

      assert_match(/libx264/, error.message)
      assert_match(/libx264/, @person.agent_engagements.sole.failures.sole.error_message)
    end
  end

  test "a frame that cannot be cut is skipped, and the analysis stands" do
    stub_gemini_reply(scenes: [ { "title" => "Way past the end", "screenshot_at_seconds" => 1 },
                                 { "title" => "Fine", "screenshot_at_seconds" => 1.5 } ])
    cutting = Fusion::Agent::VideoAnalysisAgent::Ffmpeg.method(:frame)
    seek_failing_at_one = ->(input, at:, output:) do
      raise Fusion::Agent::VideoAnalysisAgent::Ffmpeg::Error, "seek failed" if at == 1.0
      cutting.call(input, at: at, output: output)
    end
    replacing(:frame, with: seek_failing_at_one) do
      analysis = @person.analyze_video!(SceneAgent, video: @video, pinning_screenshots_to: @person.screenshots)

      assert_equal 1, @person.screenshots.size
      assert_nil analysis.agent_response.parsed.dig("scenes", 0, "screenshot")
      assert_equal "screenshot:#{analysis.id}-1.5", analysis.agent_response.parsed.dig("scenes", 1, "screenshot")
      assert_empty analysis.failures
    end
  end

  test "a provider failure is the engagement's failure, not the caller's" do
    stub_request(:post, GENERATE_URL).to_return(status: 500, body: { error: { message: "boom" } }.to_json,
      headers: { "Content-Type" => "application/json" })
    retries = RubyLLM.config.max_retries
    RubyLLM.config.max_retries = 0

    analysis = @person.analyze_video!(SceneAgent, video: @video)

    assert_nil analysis.agent_response
    assert_equal "RubyLLM::ServerError", analysis.failures.sole.error_class
  ensure
    RubyLLM.config.max_retries = retries
  end

  test "the analysis is charged to the analyzable's cost centre" do
    analysis = @person.analyze_video!(SceneAgent, video: @video)

    assert_equal workspaces(:fusion), analysis.cost_center
    usage = RubyLLM::ActiveRecord::Usage.where(chat: analysis).sole
    assert_equal "gemini", usage.provider
    assert_equal 1_200, usage.input_tokens
  end

  private
    def gemini_file
      { "name" => "files/abc123", "displayName" => "footage", "mimeType" => "video/mp4",
        "sizeBytes" => "1234", "state" => "ACTIVE", "uri" => FILE_URL,
        "createTime" => Time.now.utc.iso8601, "expirationTime" => 2.days.from_now.utc.iso8601 }
    end

    def stub_gemini_upload
      stub_request(:post, START_URL).to_return(status: 200, body: "{}",
        headers: { "X-Goog-Upload-URL" => SESSION_URL })
      stub_request(:post, SESSION_URL).to_return(status: 200, body: { "file" => gemini_file }.to_json,
        headers: { "Content-Type" => "application/json" })
      stub_request(:get, FILE_URL).to_return(status: 200, body: gemini_file.to_json,
        headers: { "Content-Type" => "application/json" })
    end

    # Shadow one of ffmpeg's steps for a test. Ffmpeg extends itself, so its steps
    # are the module's own methods; a singleton shadow sits in front and comes off.
    def replacing(ffmpeg_step, with:)
      ffmpeg = Fusion::Agent::VideoAnalysisAgent::Ffmpeg
      ffmpeg.define_singleton_method(ffmpeg_step, &with)
      yield
    ensure
      ffmpeg.singleton_class.remove_method(ffmpeg_step)
    end

    def stub_gemini_reply(reply)
      stub_request(:post, GENERATE_URL).to_return(status: 200, headers: { "Content-Type" => "application/json" },
        body: { "candidates" => [ { "content" => { "parts" => [ { "text" => reply.to_json } ], "role" => "model" },
                                    "finishReason" => "STOP" } ],
                "usageMetadata" => { "promptTokenCount" => 1_200, "candidatesTokenCount" => 80, "totalTokenCount" => 1_280 } }.to_json)
    end
end
