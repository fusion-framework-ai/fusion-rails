class Fusion::Agent::Engagement::DictationsController < ApplicationController
  include FusionPolicy::Authorizable

  # The text goes back to the reply form, for the person to read before they send it.
  # The dictation controller takes it from the element this appends.
  def create
    @engagement = Fusion::Agent::Engagement.find(params[:engagement_id])
    authorize!(@engagement.engager, action: :conversation_editable_by)

    if Fusion::Agent.dictation_model.blank?
      head :not_found
    else
      render turbo_stream: turbo_stream.append(
        ActionView::RecordIdentifier.dom_id(@engagement, :dictations), dictated)
    end
  end

  private
    def dictated
      text = Fusion::Agent::Dictation.new(params.expect(:audio), engagement: @engagement).text
      helpers.tag.span(text, data: { dictation_target: "transcript" })
    rescue Fusion::Agent::Dictation::TooLong => error
      failure(error.message)
    rescue RubyLLM::Error, RubyLLM::ConfigurationError, RubyLLM::ModelNotFoundError => error
      Rails.error.report(error, handled: true)
      failure("That could not be transcribed. Try again.")
    end

    def failure(message)
      helpers.tag.span(message, data: { dictation_target: "failure" })
    end
end
