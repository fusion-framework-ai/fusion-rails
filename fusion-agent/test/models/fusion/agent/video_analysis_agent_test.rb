require "test_helper"

class Fusion::Agent::VideoAnalysisAgentTest < ActiveSupport::TestCase
  include WebMock::API

  # A minimal concrete analysis agent — the framework's DSL exercised without the app.
  class BirdSpottingAgent < Fusion::Agent::VideoAnalysisAgent
    has_role "You are an ornithologist reviewing garden footage."
    has_job "List every bird species that appears."
    additionally "Report only birds you can actually see."
    answers_with_schema({ type: "OBJECT" })
    analyses_at_least 1.second

    def self.context_for(about) = "The garden belongs to #{about}."
  end

  # A video source quacking like an Active Storage attachment.
  class FixtureVideo
    def initialize(fixture) = @path = File.expand_path("../../../fixtures/files/#{fixture}", __dir__)
    def download(&block) = block.call(File.binread(@path))
  end

  test "the DSL defaults hold and subclasses override them" do
    assert_equal "gemini-3.1-pro-preview", Fusion::Agent::VideoAnalysisAgent.model
    assert_equal Fusion::Agent::VideoAnalysisAgent::GeminiProvider, Fusion::Agent::VideoAnalysisAgent.provider
    assert_equal 1.hour, Fusion::Agent::VideoAnalysisAgent.maximum_duration
    assert_equal 10.seconds, Fusion::Agent::VideoAnalysisAgent.minimum_duration
    assert_equal 1.second, BirdSpottingAgent.minimum_duration
  end

  test "the prompt assembles role, duration boundary, job, context, and rules in order" do
    prompt = BirdSpottingAgent.prompt_for("Alice", duration: 42.4)

    assert_equal [
      "You are an ornithologist reviewing garden footage.",
      "The recording is exactly 42 seconds long. Every timestamp you report must fall within it.",
      "List every bird species that appears.",
      "The garden belongs to Alice.",
      "Report only birds you can actually see."
    ].join("\n\n"), prompt
  end

  test "the duration callback fires before a too-short recording is refused" do
    skip "ffmpeg is not installed" unless Fusion::Agent::VideoAnalysisAgent::Ffmpeg.available?
    reported = nil

    error = assert_raises(Fusion::Agent::VideoAnalysisAgent::VideoTooShortError) do
      Fusion::Agent::VideoAnalysisAgent.analyze(FixtureVideo.new("tiny.webm"),
        on_duration: ->(seconds) { reported = seconds })
    end

    assert_in_delta 2, reported, 1
    assert_match(/too short/, error.message)
  end

  test "the Gemini provider translates rate limits into the retryable framework error" do
    skip "ffmpeg is not installed" unless Fusion::Agent::VideoAnalysisAgent::Ffmpeg.available?
    stub_request(:post, "#{Fusion::Agent::VideoAnalysisAgent::Gemini::BASE_URL}/upload/v1beta/files").to_return(status: 429,
      body: { "error" => { "message" => "slow down" } }.to_json,
      headers: { "Content-Type" => "application/json" })

    error = assert_raises(Fusion::Agent::VideoAnalysisAgent::RetryableError) { provider_analyze }
    assert_match(/slow down/, error.message)
  end

  test "the Gemini provider translates client errors into the terminal framework error" do
    skip "ffmpeg is not installed" unless Fusion::Agent::VideoAnalysisAgent::Ffmpeg.available?
    stub_request(:post, "#{Fusion::Agent::VideoAnalysisAgent::Gemini::BASE_URL}/upload/v1beta/files").to_return(status: 400,
      body: { "error" => { "message" => "no thanks" } }.to_json,
      headers: { "Content-Type" => "application/json" })

    error = assert_raises(Fusion::Agent::VideoAnalysisAgent::TerminalError) { provider_analyze }
    assert_match(/no thanks/, error.message)
  end

  private
    # The provider writes its downsampled copy next to its input, so hand it a copy in
    # a workspace — exactly how the pipeline invokes it — not the fixture itself.
    def provider_analyze
      Dir.mktmpdir do |workspace|
        path = File.join(workspace, "footage.webm")
        FileUtils.cp(file_fixture("tiny.webm"), path)
        Fusion::Agent::VideoAnalysisAgent::GeminiProvider.analyze(
          path: path, model: "test-model", prompt: "look", schema: { type: "OBJECT" })
      end
    end
end
