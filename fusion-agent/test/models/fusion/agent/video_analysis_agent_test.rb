require "test_helper"

class Fusion::Agent::VideoAnalysisAgentTest < ActiveSupport::TestCase
  class BirdSpottingAgent < Fusion::Agent::VideoAnalysisAgent
    has_role "You are an ornithologist reviewing garden footage."
    has_job "List every bird species that appears."
    additionally "Report only birds you can actually see."
    answers_with_schema({ type: "object", properties: { birds: { type: "array", items: { type: "string" } } } })
    analyses_at_least 1.second
    max_tokens_per_turn 4_000

    def self.context_for(about) = "The garden belongs to #{about.name}."
  end

  # A video source quacking like an Active Storage attachment.
  class FixtureVideo
    def initialize(path) = @path = path
    def download(&block) = block.call(File.binread(@path))
  end

  test "the DSL defaults hold and subclasses override them" do
    assert_equal "gemini-3.1-pro-preview", Fusion::Agent::VideoAnalysisAgent.model
    assert_equal 1.hour, Fusion::Agent::VideoAnalysisAgent.maximum_duration
    assert_equal 10.seconds, Fusion::Agent::VideoAnalysisAgent.minimum_duration
    assert_equal 32_000, Fusion::Agent::VideoAnalysisAgent.output_token_limit
    assert_equal 1.second, BirdSpottingAgent.minimum_duration
    assert_equal 4_000, BirdSpottingAgent.output_token_limit
  end

  test "the system prompt is the persona and the engager's context; the footage's length rides the user message" do
    engagement = people(:ringo).engage_agent!(BirdSpottingAgent)

    assert_equal "#{BirdSpottingAgent.instructions}\n\nThe garden belongs to Ringo Starr.",
      BirdSpottingAgent.system_prompt_for(engagement)
    assert_equal "The recording is exactly 42 seconds long. Every timestamp you report must fall within it.",
      Fusion::Agent::VideoAnalysisAgent::Footage.new(path: "x", duration: 42.4, upload: nil).prompt
  end

  test "a too-short recording is refused before anything is uploaded" do
    skip "ffmpeg is not installed" unless Fusion::Agent::VideoAnalysisAgent::Ffmpeg.available?

    error = assert_raises(Fusion::Agent::VideoAnalysisAgent::VideoTooShortError) do
      Fusion::Agent::VideoAnalysisAgent.with_footage(FixtureVideo.new(file_fixture("tiny.webm")), provider: :gemini) { flunk "the footage was accepted" }
    end
    assert_match(/too short/, error.message)
  end
end
