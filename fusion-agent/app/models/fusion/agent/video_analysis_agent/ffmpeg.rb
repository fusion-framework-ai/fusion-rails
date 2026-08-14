require "open3"

# Shells out to ffmpeg/ffprobe for the video analysis pipeline: remux
# rebuilds the seek cues MediaRecorder webm lacks, downsample produces the small copy
# the provider ingests, and frame extracts step screenshots at nominated timestamps.
# Pipeline machinery — it lives with the capability, not in the app's domain.
class Fusion::Agent::VideoAnalysisAgent
  module Ffmpeg
    class Error < StandardError; end

    extend self

    def available?
      system("ffmpeg -version > /dev/null 2>&1") && system("ffprobe -version > /dev/null 2>&1")
    end

    # Lossless container rewrite. MediaRecorder streams carry no duration or cue index,
    # which breaks seeking — and with it timestamp accuracy and frame extraction.
    def remux(input, output)
      run "ffmpeg", "-y", "-i", input.to_s, "-c", "copy", output.to_s
    end

    # The pre-upload recipe: 1 fps aligns with Gemini's own video
    # sampling, native resolution keeps screen text readable, mono 64k audio is ample
    # for narration. Cuts the upload to a fraction of the original.
    def downsample(input, output)
      run "ffmpeg", "-y", "-i", input.to_s, "-vf", "fps=1", "-c:v", "libx264",
        "-preset", "veryfast", "-c:a", "aac", "-b:a", "64k", "-ac", "1", output.to_s
    end

    def frame(input, at:, output:)
      run "ffmpeg", "-y", "-ss", at.to_s, "-i", input.to_s, "-frames:v", "1",
        "-q:v", "3", output.to_s
    end

    def duration(input)
      run("ffprobe", "-v", "error", "-show_entries", "format=duration",
        "-of", "default=noprint_wrappers=1:nokey=1", input.to_s).to_f
    end

    private
      def run(*command)
        output, error, status = Open3.capture3(*command)
        unless status.success?
          raise Error, "#{command.first} failed (#{status.exitstatus}): #{error.strip.lines.last(3).join.strip}"
        end
        output
      end
  end
end
