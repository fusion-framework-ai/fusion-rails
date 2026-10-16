class User::OneTimePasscodesController < ApplicationController
  layout "auth"
  allow_unauthenticated_access
  rate_limit to: 10, within: 3.minutes, only: :create,
    with: -> { redirect_to new_session_url, alert: "Try again later." }

  def create
    user = User.active.find_by(email_address: params[:email_address])
    if user.present?
      one_time_passcode = user.one_time_passcodes.create!
      User::OneTimePasscodeMailer.send_code(one_time_passcode).deliver_later
    end
    redirect_to edit_user_one_time_passcode_path(one_time_passcode || SecureRandom.uuid),
      notice: "We sent a 6-digit code to your email."
  end

  def edit
    @one_time_passcode = User::OneTimePasscode.active.find_by(uuid: params[:id]) || User::OneTimePasscode.new
  end

  def update
    @one_time_passcode = User::OneTimePasscode.find_by(uuid: params[:id])

    if @one_time_passcode&.expired? || @one_time_passcode&.used?
      redirect_to new_session_path, alert: "Code expired or not found. Please try again."
    elsif @one_time_passcode&.locked_out?
      @one_time_passcode.mark_used!
      redirect_to new_session_path, alert: "Too many attempts. Please request a new code."
    elsif @one_time_passcode&.matches_code?(one_time_passcode_params[:user_provided_code])
      @one_time_passcode.mark_used!
      start_new_session_for @one_time_passcode.user
      redirect_to after_authentication_url
    else
      @one_time_passcode&.increment!(:attempts)
      @one_time_passcode = User::OneTimePasscode.new if @one_time_passcode.blank?
      flash[:alert] = "Invalid code. Please try again."
      render :edit, status: :unprocessable_entity
    end
  end

  private

  def one_time_passcode_params
    params.require(:user_one_time_passcode).permit(:user_provided_code)
  end
end
