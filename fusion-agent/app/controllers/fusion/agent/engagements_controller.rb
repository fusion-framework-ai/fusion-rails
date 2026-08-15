# The generic conversation page: any engagement renders through its engager's
# conversation_partial convention. Access follows the engager's conversation
# audience (Fusion::Agent::Engagable#conversation_visible_to?/conversation_editable_by?) —
# the record's own policy by default, stricter where the engager says so.
class Fusion::Agent::EngagementsController < ApplicationController
  # The asking travels with the controller — a host that authorizes app-wide
  # already has this in its ancestors (a re-include is a no-op); a host that
  # does not still gets a conversation page that gates on its engager.
  include FusionPolicy::Authorizable

  layout "auto"

  def show
    @engagement = Fusion::Agent::Engagement.find(params[:id])
    authorize!(@engagement.engager, action: :conversation_visible_to)
  end
end
