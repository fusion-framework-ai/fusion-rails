# Asks the same person in again: a new invitation, sent at once. Keyed by the
# invitation's id, not its token, because the token accepts the invitation and an
# admin's address bar is no place for it.
class UserInvitations::ResendsController < ApplicationController
  include FusionPolicy::Authorizable

  def create
    invitation = User::Invitation.find(params[:user_invitation_id])
    authorize! invitation, action: :editable
    invitation.resend!

    redirect_to user_invitations_path, notice: "Invitation resent to #{invitation.email_address}."
  end
end
