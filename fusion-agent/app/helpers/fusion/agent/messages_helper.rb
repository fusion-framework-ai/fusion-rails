module Fusion::Agent::MessagesHelper
  # The proposed form's own buttons speak in canned words (_change_proposal.html.erb),
  # and the agent's rules already give those exact words their meaning — rendering
  # recognises them the same way, so a proposal response reads as a status line with
  # its outcome, not as something the user typed into the composer.
  def proposal_response_kind(message)
    return unless message.user?
    case message.content
    when /\AI saved / then :saved
    when /\ACancel that — / then :cancelled
    end
  end
end
