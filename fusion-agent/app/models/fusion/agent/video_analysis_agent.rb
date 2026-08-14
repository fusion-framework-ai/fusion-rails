# The base class for agents that analyse a video — mirroring Fusion::Agent::Base for
# conversational agents: subclasses declare their role, job, schema, model, provider,
# and which moments of the footage deserve a pinned screenshot. The pipeline lives
# here too: fetch, remux, duration guards, and the provider round-trip. Invoked through
# Fusion::Agent::VideoAnalyzable#analyze_video!, which owns the Fusion::Agent::VideoAnalysis activity
# record around a run; a model other than Gemini is a new provider plus one
# uses_provider declaration.
class Fusion::Agent::VideoAnalysisAgent
  class Error < StandardError; end
  class RetryableError < Error; end
  class TerminalError < Error; end
  class VideoTooLongError < TerminalError; end
  class VideoTooShortError < TerminalError; end

  class << self
    def has_role(text) = @role = text
    def has_job(text) = @job = text
    def additionally(text) = @also = text
    def uses_model(model) = @model = model
    def uses_provider(provider) = @provider = provider
    def analyses_at_most(duration) = @maximum_duration = duration
    def analyses_at_least(duration) = @minimum_duration = duration

    # The schema is also the screenshot declaration: any node of the response carrying
    # a non-null `screenshot_at_seconds` gets a frame cut at that offset when the
    # caller pins screenshots (Fusion::Agent::VideoAnalyzable#analyze_video!).
    def answers_with_schema(schema) = @schema = schema

    def role = @role
    def job = @job
    def also = @also
    def model = @model ||= "gemini-3.1-pro-preview"
    def provider = @provider ||= GeminiProvider
    def schema = @schema
    def maximum_duration = @maximum_duration ||= 1.hour
    def minimum_duration = @minimum_duration ||= 10.seconds

    # Optional grounding appended to the prompt — subclasses know their subject
    # (mirrors Fusion::Agent::Base.context_for(engager)).
    def context_for(about) = nil

    def analyze(video, about: nil, reusing_upload: nil,
                on_progress: ->(status) { }, on_duration: ->(seconds) { },
                on_upload: ->(reference) { }, &results)
      new(video, about:, reusing_upload:, on_progress:, on_duration:, on_upload:)
        .analyze(&results)
    end

    # The full prompt: agent, the hard duration boundary (ffprobe's number, so the
    # model can never assert footage that does not exist), the job, and grounding.
    def prompt_for(about, duration:)
      [ role,
        "The recording is exactly #{duration.round} seconds long. " \
        "Every timestamp you report must fall within it.",
        job, context_for(about), also ].compact_blank.join("\n\n")
    end
  end

  def initialize(video, about:, reusing_upload:, on_progress:, on_duration:, on_upload:)
    @video = video
    @about = about
    @reusing_upload = reusing_upload
    @on_progress = on_progress
    @on_duration = on_duration
    @on_upload = on_upload
  end

  # Runs the pipeline and yields the result while the workspace — and with it frame
  # extraction — is still available. The provider's uploaded copy is deliberately
  # kept: a failed run retries against it until the provider reaps it (Gemini: 48
  # hours) and the next run lazily re-uploads.
  def analyze
    Dir.mktmpdir("video-analysis") do |workspace|
      @on_progress.call(:preparing)
      footage = remux(download(workspace))
      duration = guarded_duration(footage)

      generation = self.class.provider.analyze(
        path: footage,
        model: self.class.model,
        prompt: self.class.prompt_for(@about, duration: duration),
        schema: self.class.schema,
        reusing_upload: @reusing_upload,
        on_upload: @on_upload,
        on_progress: @on_progress)

      result = Result.new(generation: generation, duration: duration, footage: footage)
      yield result if block_given?
      result
    end
  rescue Ffmpeg::Error => error
    raise TerminalError, error.message
  end

  private
    def download(workspace)
      File.join(workspace, "original").tap do |path|
        File.open(path, "wb") do |file|
          @video.download { |chunk| file.write(chunk) }
        end
      end
    end

    # Lossless container rewrite: browser-recorded streams carry no duration or cue
    # index, which breaks seeking — and with it timestamps and frame extraction.
    def remux(original)
      "#{original}-remuxed.webm".tap { |path| Ffmpeg.remux(original, path) }
    end

    # The duration callback fires before the guards raise, so callers can persist the
    # real footage length even for recordings that are refused.
    def guarded_duration(footage)
      seconds = Ffmpeg.duration(footage)
      @on_duration.call(seconds)
      if seconds > self.class.maximum_duration
        raise VideoTooLongError, "recording is #{(seconds / 60).round} minutes — " \
          "at most #{(self.class.maximum_duration / 60).to_i} minutes can be analysed"
      end
      if seconds < self.class.minimum_duration
        raise VideoTooShortError, "recording is #{seconds.round} seconds — too short to " \
          "analyse (minimum #{self.class.minimum_duration.to_i} seconds)"
      end
      seconds
    end

  class Result
    attr_reader :duration

    delegate :input_tokens, :output_tokens, :cached_tokens, :thinking_tokens,
      to: :generation

    def initialize(generation:, duration:, footage:)
      @generation = generation
      @duration = duration
      @footage = footage
    end

    # The parsed analysis content — the generation's answer, under the name every
    # caller has always read it by.
    def response
      generation.content
    end

    # A JPEG frame cut from the full-quality footage at the given offset, clamped
    # inside it. Only valid while the analysis workspace is open — extract frames
    # inside the analyze block.
    def frame_at(seconds)
      output = "#{@footage}-frame-#{seconds.to_f}.jpg"
      Ffmpeg.frame(@footage, at: seconds.to_f.clamp(0, [ @duration - 1, 0 ].max), output: output)
      File.open(output)
    end

    private
      attr_reader :generation
  end
end
