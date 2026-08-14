# The generic conversation page: any engagement renders through its engager's
# conversation_partial convention. Access follows the engager's conversation
# audience (Fusion::Agent::Engagable#conversation_visible_to?/conversation_editable_by?) —
# the record's own policy by default, stricter where the engager says so.
class Fusion::Agent::EngagementsController < ApplicationController
  layout "auto"

  def show
    @engagement = Fusion::Agent::Engagement.find(params[:id])
    authorize!(@engagement.engager, action: :conversation_visible_to)
  end
end
