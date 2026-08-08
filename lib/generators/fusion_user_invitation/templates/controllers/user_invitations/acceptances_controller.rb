class UserInvitations::AcceptancesController < ApplicationController
  layout "auth"
  allow_unauthenticated_access
  rate_limit to: 10, within: 3.minutes, only: :create,
    with: -> { redirect_to new_session_url, alert: "Try again later." }

  before_action :set_invitation
  # Only on show. A create for an already-accepted invitation is how a double-click
  # arrives, and the model answers that one by checking the password.
  before_action :refuse_unusable_invitation, only: :show

  def show
  end

  def create
    if @invitation.accept(password: params[:password])
      start_new_session_for @invitation.user
      redirect_to after_authentication_url
    else
      flash.now[:alert] = @invitation.errors.full_messages.to_sentence
      render :show, status: :unprocessable_entity
    end
  end

  private
    def set_invitation
      @invitation = User::Invitation.find_by!(token: params[:user_invitation_token])
    end

    # Three ways an invitation is unusable, and three different things the person
    # should do about it.
    def refuse_unusable_invitation
      if @invitation.accepted?
        redirect_to new_session_path, notice: "This invitation has already been accepted — sign in below."
      elsif @invitation.expired?
        redirect_to new_session_path, alert: "This invitation has expired. Ask an administrator to send you a new one."
      elsif @invitation.user_already_exists?
        redirect_to new_session_path, notice: "You already have an account — sign in below."
      end
    end
end
