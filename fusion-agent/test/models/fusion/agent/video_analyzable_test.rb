require "test_helper"

# The host's whole video surface is one call, analyze_video!, and this is what it
# promises: an activity row journals the run, a still-live upload is reused, the
# frames the response asks for are pinned before the response persists, and a
# failure is recorded before it is raised. The agent here is a stand-in that plays
# the pipeline's callbacks without touching ffmpeg or a provider.
class Fusion::Agent::VideoAnalyzableTest < ActiveSupport::TestCase
  class PlaybackAgent < Fusion::Agent::VideoAnalysisAgent
    has_role "You narrate footage"

    class << self
      attr_accessor :seen_upload, :response, :failure

      def analyze(video, about:, reusing_upload:, on_progress:, on_duration:, on_upload:)
        self.seen_upload = reusing_upload
        on_progress.call(:preparing)
        on_duration.call(12.4)
        raise failure if failure

        on_upload.call("files/fresh-upload") if reusing_upload.blank?
        on_progress.call(:analyzing)
        yield Playback.new(response)
      end
    end

    Playback = Struct.new(:response) do
      def duration = 12.4
      def frame_at(seconds) = StringIO.new("jpeg-at-#{seconds}")
      def input_tokens = nil
      def output_tokens = nil
      def cached_tokens = nil
      def thinking_tokens = nil
    end
  end

  setup do
    @person = people(:ringo)
    PlaybackAgent.seen_upload = nil
    PlaybackAgent.failure = nil
    PlaybackAgent.response = { "scenes" => [
      { "title" => "Opening", "screenshot_at_seconds" => 3 },
      { "title" => "Middle", "screenshot_at_seconds" => nil }
    ] }
  end

  test "a run journals into one activity: duration, upload, findings, completion" do
    activity = @person.analyze_video!(PlaybackAgent, video: :footage)

    assert activity.completed?
    assert_equal 12, activity.duration_seconds
    assert_equal "files/fresh-upload", activity.upload_reference
    assert_equal "Opening", activity.response.dig("scenes", 0, "title")
    assert_nil PlaybackAgent.seen_upload
  end

  test "the next run reuses the newest still-live upload rather than uploading again" do
    first = @person.analyze_video!(PlaybackAgent, video: :footage)

    second = @person.analyze_video!(PlaybackAgent, video: :footage)

    assert_equal first.upload_reference, PlaybackAgent.seen_upload
    assert_equal first.upload_reference, second.upload_reference
  end

  test "frames the response asks for are pinned to the collection and stamped into the response" do
    activity = @person.analyze_video!(PlaybackAgent, video: :footage,
      pinning_screenshots_to: @person.screenshots)

    key = "#{activity.id}-3.0"
    assert_equal [ "#{key}.jpg" ], @person.screenshots.map { |shot| shot.filename.to_s }
    assert_equal "jpeg-at-3", @person.screenshots.first.download
    assert_equal "screenshot:#{key}", activity.response.dig("scenes", 0, "screenshot")
    assert_nil activity.response.dig("scenes", 1, "screenshot")
  end

  test "without a collection nothing is pinned and the response is stored as returned" do
    activity = @person.analyze_video!(PlaybackAgent, video: :footage)

    assert_empty @person.screenshots
    assert_nil activity.response.dig("scenes", 0, "screenshot")
  end

  test "a failure is recorded on the activity, keeps the upload for a retry, and is raised" do
    PlaybackAgent.failure = Fusion::Agent::VideoAnalysisAgent::RetryableError.new("rate limited")
    @person.video_analyses.create!(agent_type: PlaybackAgent.name, upload_reference: "files/earlier")

    error = assert_raises(Fusion::Agent::VideoAnalysisAgent::RetryableError) do
      @person.analyze_video!(PlaybackAgent, video: :footage)
    end

    activity = @person.video_analyses.order(:created_at).last
    assert_equal "rate limited", error.message
    assert activity.failed?
    assert_match(/RetryableError: rate limited/, activity.error)
    assert_equal "files/earlier", activity.upload_reference
    assert_equal 12, activity.duration_seconds
  end
end
