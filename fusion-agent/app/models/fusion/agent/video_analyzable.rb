# The library's second first-class verb, parallel to Fusion::Agent::Engagable: engagable
# things converse with agents; video analyzable things have agents watch their
# footage. `analyze_video!` owns everything around a run — the Fusion::Agent::VideoAnalysis
# activity row it journals into, the reuse of a still-live provider upload, the
# screenshots pinned while the pipeline workspace is open, and the spend — so an
# includer's whole surface is one call with an agent:
#
#   analyze_video!(Agents::RecordingAnalysisAgent,
#     video:, pinning_screenshots_to: screenshots)
#
# Returns the completed activity — tool surfaces hand the model its response;
# raises the agent's error taxonomy after recording the failure on the activity,
# so a retry can reuse its upload.
module Fusion::Agent::VideoAnalyzable
  extend ActiveSupport::Concern

  included do
    has_many :video_analyses, class_name: "Fusion::Agent::VideoAnalysis", as: :analyzable,
      dependent: :destroy
  end

  # Have an agent analyse a video. `pinning_screenshots_to:` names the attachment
  # collection that holds the frames when the analysis completes: every node of the
  # response carrying a non-null `screenshot_at_seconds` gets a frame cut at that
  # offset — the agent's schema is the declaration — named "<activity id>-<seconds>"
  # so a citation can address it, with a `screenshot` handle stamped onto the node
  # before the response persists.
  def analyze_video!(agent, video:, pinning_screenshots_to: nil)
    activity = video_analyses.create!(agent_type: agent.name,
      upload_reference: latest_upload_reference)
    agent.analyze(video,
      about: self,
      reusing_upload: activity.upload_reference,
      on_progress: ->(status) { activity.update!(status: status) },
      on_upload: ->(reference) { activity.update!(upload_reference: reference) },
      on_duration: ->(seconds) { activity.update!(duration_seconds: seconds.round) }) do |result|
      pin_screenshots(activity, result, pinning_screenshots_to)
      activity.record_findings(result)
    end
    activity.completed!
    activity
  rescue Fusion::Agent::VideoAnalysisAgent::Error => error
    activity.record_failure(error)
    raise
  end

  private
    # The provider's copy of the footage outlives the activity that uploaded it —
    # a new activity starts from the newest reference and lazily re-uploads only
    # once the provider has reaped it.
    def latest_upload_reference
      video_analyses.with_upload.order(:created_at).last&.upload_reference
    end

    # Cut and stamp before the response persists, so the stamped handles travel with
    # it everywhere — the tool result, whatever a writer reads, the UI.
    def pin_screenshots(activity, result, collection)
      return if collection.nil?

      moments = screenshot_moments(result.response)
      return if moments.none?

      activity.extracting!
      moments.each do |node|
        key = "#{activity.id}-#{node["screenshot_at_seconds"].to_f}"
        collection.attach(io: result.frame_at(node["screenshot_at_seconds"]),
          filename: "#{key}.jpg", content_type: "image/jpeg")
        node["screenshot"] = "screenshot:#{key}"
      end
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
