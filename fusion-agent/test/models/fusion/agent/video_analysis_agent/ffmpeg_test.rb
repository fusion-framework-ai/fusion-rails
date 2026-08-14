require "test_helper"

# Runs against the real binaries — installed in CI, `brew install ffmpeg` locally.
class FfmpegTest < ActiveSupport::TestCase
  Ffmpeg = Fusion::Agent::VideoAnalysisAgent::Ffmpeg
  setup do
    skip "ffmpeg is not installed" unless Ffmpeg.available?
    @video = file_fixture("tiny.webm")
  end

  test "remux losslessly rewrites the container" do
    Dir.mktmpdir do |dir|
      output = File.join(dir, "remuxed.webm")

      Ffmpeg.remux(@video, output)

      assert_in_delta 2.0, Ffmpeg.duration(output), 0.5
    end
  end

  test "downsample produces the small analysis copy" do
    Dir.mktmpdir do |dir|
      output = File.join(dir, "downsampled.mp4")

      Ffmpeg.downsample(@video, output)

      assert_in_delta 2.0, Ffmpeg.duration(output), 0.5
    end
  end

  test "frame extracts a screenshot at the timestamp" do
    Dir.mktmpdir do |dir|
      output = File.join(dir, "frame.jpg")

      Ffmpeg.frame(@video, at: 1.0, output: output)

      assert File.read(output, 2).start_with?("\xFF\xD8".b), "expected JPEG magic bytes"
    end
  end

  test "duration reads the source length" do
    assert_in_delta 2.0, Ffmpeg.duration(@video), 0.5
  end

  test "a failed command raises with the tool's stderr" do
    error = assert_raises Ffmpeg::Error do
      Ffmpeg.remux("/nonexistent/input.webm", "/tmp/never-written.webm")
    end
    assert_match(/ffmpeg failed/, error.message)
  end
end
