# An agent that watches footage: a persona like any other (role, job, schema,
# model), engaged through Fusion::Agent::VideoAnalyzable#analyze_video! with the
# recording as its one user message. The footage pipeline lives here: download,
# remux, duration guards, downsample, upload to the provider's Files API.
class Fusion::Agent::VideoAnalysisAgent < Fusion::Agent::Base
  class Error < Fusion::Agent::Error; end
  class TerminalError < Error; end
  class VideoTooLongError < TerminalError; end
  class VideoTooShortError < TerminalError; end

  DEFAULT_MODEL = "gemini-3.1-pro-preview"

  class << self
    def analyses_at_most(duration) = @maximum_duration = duration
    def analyses_at_least(duration) = @minimum_duration = duration

    def model = @model || DEFAULT_MODEL
    def maximum_duration = @maximum_duration || 1.hour
    def minimum_duration = @minimum_duration || 10.seconds
    # A transcript plus every step is long.
    def output_token_limit = @output_token_limit || 32_000

    # The footage ready for a turn, with its workspace open for the block: frames
    # are cut from the full-quality copy, which lives only there. ffmpeg refusing
    # the footage is the agent's error; the provider's errors are RubyLLM's, and
    # the caller records them on the engagement.
    def with_footage(video, provider:, reusing: nil)
      Dir.mktmpdir("video-analysis") do |workspace|
        footage, duration = prepared(video, workspace)
        yield Footage.new(path: footage, duration: duration, upload: reusing || upload(footage, provider))
      end
    end

    private
      def prepared(video, workspace)
        footage = remux(download(video, workspace))
        [ footage, guarded_duration(footage) ]
      rescue Ffmpeg::Error => error
        raise TerminalError, error.message
      end

      def download(video, workspace)
        File.join(workspace, "original").tap do |path|
          File.open(path, "wb") { |file| video.download { |chunk| file.write(chunk) } }
        end
      end

      # Lossless container rewrite: browser-recorded streams carry no duration or cue
      # index, which breaks seeking, and with it timestamps and frame extraction.
      def remux(original)
        "#{original}-remuxed.webm".tap { |path| Ffmpeg.remux(original, path) }
      end

      def guarded_duration(footage)
        seconds = Ffmpeg.duration(footage)
        if seconds > maximum_duration
          raise VideoTooLongError, "recording is #{(seconds / 60).round} minutes — " \
            "at most #{(maximum_duration / 60).to_i} minutes can be analysed"
        end
        if seconds < minimum_duration
          raise VideoTooShortError, "recording is #{seconds.round} seconds — too short to " \
            "analyse (minimum #{minimum_duration.to_i} seconds)"
        end
        seconds
      end

      # Gemini streams from disk (StreamingUpload); RubyLLM's upload holds the file in
      # memory, which only a provider without a streaming path here is left with.
      def upload(footage, provider)
        downsampled = "#{footage}-downsampled.mp4".tap { |output| Ffmpeg.downsample(footage, output) }
        provider == :gemini ? StreamingUpload.gemini(downsampled) : RubyLLM.upload(downsampled, provider: provider)
      rescue Ffmpeg::Error => error
        raise TerminalError, error.message
      end
  end

  Footage = Struct.new(:path, :duration, :upload, keyword_init: true) do
    # ffprobe's number, so the model can never assert footage that does not exist.
    def prompt
      "The recording is exactly #{duration.round} seconds long. " \
        "Every timestamp you report must fall within it."
    end

    # The path of a JPEG frame at the given offset, clamped inside the footage.
    def frame_at(seconds)
      "#{path}-frame-#{seconds.to_f}.jpg".tap do |output|
        Ffmpeg.frame(path, at: seconds.to_f.clamp(0, [ duration - 1, 0 ].max), output: output)
      end
    end
  end
end
