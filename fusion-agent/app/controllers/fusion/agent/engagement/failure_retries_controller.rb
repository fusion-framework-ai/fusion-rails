class Fusion::Agent::Engagement::FailureRetriesController < ApplicationController
  include FusionPolicy::Authorizable

  # Another go at the turn a failure ended. Only the trailing failure can be retried, so a
  # double-click, a stale page, or a conversation that has since moved on asks for
  # nothing — and the pane comes straight back either way, showing the waiting spinner in
  # place of the error while the new turn runs.
  def create
    @engagement = Fusion::Agent::Engagement.find(params[:engagement_id])
    authorize!(@engagement.engager, action: :conversation_editable_by)

    @engagement.failed_turn&.retry!

    render turbo_stream: turbo_stream.replace(
      ActionView::RecordIdentifier.dom_id(@engagement, :conversation),
      method: :morph, **@engagement.engager.conversation_partial(@engagement))
  end
end
