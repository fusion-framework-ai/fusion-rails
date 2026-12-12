class Fusion::Agent::Engagement::LiveDictationsController < ApplicationController
  include FusionPolicy::Authorizable

  before_action :set_engagement

  # The dictation controller opens the socket whose address this appends.
  def create
    if Fusion::Agent.live_dictation?
      render turbo_stream: turbo_stream.append(ActionView::RecordIdentifier.dom_id(@engagement, :dictations), socket)
    else
      head :not_found
    end
  end

  # The dictation is over, and the browser says how many seconds it sent.
  def update
    if Fusion::Agent.live_dictation?
      live_dictation.record(seconds: params.expect(:seconds))
      head :no_content
    else
      head :not_found
    end
  end

  private
    def set_engagement
      @engagement = Fusion::Agent::Engagement.find(params[:engagement_id])
      authorize!(@engagement.engager, action: :conversation_editable_by)
    end

    def live_dictation
      Fusion::Agent::LiveDictation.new(engagement: @engagement)
    end

    def socket
      helpers.tag.span(data: { dictation_target: "socket", url: live_dictation.socket_url })
    rescue Fusion::Agent::LiveDictation::Refused, RubyLLM::Error, RubyLLM::ConfigurationError,
           RubyLLM::ModelNotFoundError, SocketError, SystemCallError, Timeout::Error => error
      Rails.error.report(error, handled: true)
      helpers.tag.span("That could not be transcribed. Try again.", data: { dictation_target: "failure" })
    end
end
