require "net/http"

# A dictation the browser streams to the provider itself, so the words show as they are
# spoken. The key stays on the server: the browser gets a socket address that works once.
class Fusion::Agent::LiveDictation
  # The provider ends a session this long, so a microphone left open stops costing.
  MAXIMUM_SECONDS = 300

  class Refused < Fusion::Agent::Error; end

  def initialize(engagement:)
    @engagement = engagement
  end

  def socket_url
    query = { model_id: model.id, token: token, commit_strategy: "manual" }.to_query
    "#{provider.api_base.sub(/\Ahttp/, "ws")}/v1/speech-to-text/realtime?#{query}"
  end

  # The provider never tells the server what a session used, so the browser reports
  # the seconds it sent. The row is owned as a recorded dictation's is.
  def record(seconds:)
    RubyLLM::Accounting::Usage.owned_by(@engagement.cost_center) do
      usage = RubyLLM::Accounting::Usage::Tracker.new(
        operation: :transcription, provider: provider, model: model, config: RubyLLM.config)
      usage.start
      usage.succeed_attempts(tokens: [ RubyLLM::Tokens.new(audio_seconds: seconds.to_f.clamp(0, MAXIMUM_SECONDS)) ])
    end
  end

  private
    def token
      response = token_response
      if response.is_a?(Net::HTTPSuccess)
        JSON.parse(response.body).fetch("token")
      else
        raise Refused, "The provider gave no token for a live dictation: HTTP #{response.code}"
      end
    end

    # The person is holding a key down, so the provider is given seconds, not a minute.
    def token_response
      uri = URI.join("#{provider.api_base}/", "v1/single-use-token/realtime_scribe?max_session_duration_seconds=#{MAXIMUM_SECONDS}")
      Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: 5, read_timeout: 5) do |http|
        http.post(uri.request_uri, "", provider.headers)
      end
    end

    def model = resolved.first
    def provider = resolved.last

    def resolved
      @resolved ||= RubyLLM::Models.resolve(Fusion::Agent.dictation_model)
    end
end
