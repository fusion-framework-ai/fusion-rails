class Fusion::Agent::Engagement::MessagesController < ApplicationController
  include FusionPolicy::Authorizable

  # Two things arrive here: the user typing a reply, and a proposed form resolving
  # through its own buttons. Either way we render the conversation back immediately so
  # the user's words and the waiting spinner appear at once — the agent's reply and the
  # redrafted document then arrive later via the engageable's broadcast.
  def create
    @engagement = Fusion::Agent::Engagement.find(params[:engagement_id])
    authorize!(@engagement.engager, action: :conversation_editable_by)

    if params[:change_proposal_id].present?
      resolve_change_proposal
    elsif params[:content].present?
      @engagement.reply_to_agent!(params[:content])
    end

    render turbo_stream: turbo_stream.replace(
      ActionView::RecordIdentifier.dom_id(@engagement, :conversation),
      method: :morph, **@engagement.engager.conversation_partial(@engagement))
  end

  private
    # The browser reports what the form's buttons did, not what to say — the words belong
    # to the proposal, which knows what it drafted and what a submission created. Found
    # through the engagement, so a proposal id from elsewhere reaches nothing, and the
    # outcome is read rather than passed through, so an unexpected value can't reach the
    # enum.
    def resolve_change_proposal
      proposal = @engagement.change_proposals.find(params[:change_proposal_id])

      # created_id is the confirmation marker's own word for it (auto/inline_created);
      # the proposal calls it what it is.
      if params[:outcome] == "applied"
        proposal.apply!(subject_id: params[:created_id])
      else
        proposal.reject!
      end

      @engagement.reply_to_agent!(proposal.outcome_message)
    end
end
