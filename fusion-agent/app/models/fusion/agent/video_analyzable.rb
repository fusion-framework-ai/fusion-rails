# Engagable's sibling verb: video analyzable things have agents watch their
# footage. The analysis is an engagement — one user message carrying the
# recording, one reply on the agent's schema — so it has an engager, a cost
# centre and failures like any other. A retry is another analyze_video!, which
# reuses a live upload of the same footage; the failure pane's retry re-runs
# only a chat turn.
#
#   analysis = analyze_video!(Agents::RecordingAnalysisAgent,
#     video:, pinning_screenshots_to: screenshots)
#   analysis.agent_response&.parsed   # nil when the analysis failed
module Fusion::Agent::VideoAnalyzable
  extend ActiveSupport::Concern
  include Fusion::Agent::Engagable

  # Returns the engagement, answered or failed: agent_response is nil when the
  # analysis failed, and the failure is on the engagement — the provider's
  # refusals, the transport's, a reply that was not the schema's JSON. Raises the
  # agent's own errors — footage too long or short, ffmpeg refusing it — after
  # recording them.
  #
  # `pinning_screenshots_to:` names the attachment collection for the frames the
  # reply asks for: every node carrying a numeric `screenshot_at_seconds` gets a
  # frame at that offset, named "<engagement id>-<seconds>" so a citation can address
  # it, and a `screenshot` handle stamped onto the node before the reply is stored.
  def analyze_video!(agent, video:, pinning_screenshots_to: nil)
    engagement = engage_agent!(agent)
    engagement.entitle_from(video.try(:filename).to_s.presence || "Video analysis")
    source = video_source(video)
    begin
      agent.with_footage(video, provider: engagement.provider.to_sym,
                         reusing: reusable_video_upload(engagement, source)) do |footage|
        engagement.messages.create!(role: :user, content: footage.prompt, provider_file_id: footage.upload.id,
          provider_file_source: source, provider_file_expires_at: footage.upload.expires_at)
        engagement.generate_agent_response
        pin_screenshots(engagement, footage, pinning_screenshots_to)
      end
    rescue Fusion::Agent::VideoAnalysisAgent::Error => error
      engagement.record_failure(error)
      raise
    rescue *Fusion::Agent::Engagement::TURN_ERRORS => error
      engagement.record_failure(error)
    end
    engagement
  end

  private
    # What identifies the footage across analyses: an Active Storage attachment's
    # checksum. Footage without one is never reused.
    def video_source(video)
      video.try(:checksum).presence
    end

    # The provider keeps an upload for a while (Gemini: 48 hours; some providers
    # report no expiry); a retry within that window reuses the same footage's upload
    # on the same provider. Not found at the provider means upload.
    def reusable_video_upload(engagement, source)
      return if source.nil?

      uploads = Fusion::Agent::Message.where(chat_id: agent_engagements.select(:id), provider_file_source: source)
      message = uploads.where(provider_file_expires_at: nil)
        .or(uploads.where(provider_file_expires_at: 1.minute.from_now..))
        .order(created_at: :desc).first
      return if message.nil?

      RubyLLM::UploadedFile.find(message.provider_file_id, provider: engagement.provider.to_sym)
    rescue *Fusion::Agent::Engagement::TURN_ERRORS
      nil
    end

    def pin_screenshots(engagement, footage, collection)
      reply = engagement.agent_response
      return if reply.nil?

      response = reply.parsed
      raise JSON::ParserError, "the provider returned no analysis (#{reply.finish_reason})" if response.nil?

      moments = collection ? screenshot_moments(response) : []
      moments.each do |node|
        seconds = Float(node["screenshot_at_seconds"], exception: false)
        next Rails.logger.warn("fusion-agent: no frame at #{node["screenshot_at_seconds"].inspect}") if seconds.nil?

        key = "#{engagement.id}-#{seconds}"
        File.open(footage.frame_at(seconds), "rb") do |frame|
          collection.attach(io: frame, filename: "#{key}.jpg", content_type: "image/jpeg")
        end
        node["screenshot"] = "screenshot:#{key}"
      rescue Fusion::Agent::VideoAnalysisAgent::Ffmpeg::Error => error
        # The analysis stands without this frame.
        Rails.logger.warn("fusion-agent: no frame at #{key}: #{error.message}")
      end
      reply.update!(content: response.to_json) if moments.any?
    rescue JSON::ParserError => error
      # A reply that is not the schema's JSON — clipped at the output budget, blocked
      # by the provider — is no analysis; it goes, so agent_response is nil for every
      # failure.
      engagement.record_failure(Fusion::Agent::VideoAnalysisAgent::TerminalError.new(
        "the reply was not the analysis schema's JSON: #{error.message}"))
      reply.destroy
    end

    def screenshot_moments(node)
      case node
      when Hash
        own = node["screenshot_at_seconds"].present? ? [ node ] : []
        own + node.values.flat_map { |value| screenshot_moments(value) }
      when Array
        node.flat_map { |value| screenshot_moments(value) }
      else
        []
      end
    end
end
