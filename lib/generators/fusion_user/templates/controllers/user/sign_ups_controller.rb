# The second step of signing up: the code sent to the address, the person's name, and
# a password. The code proves the person owns the address. A page reached by an
# address that already has an account has no code behind it, and refuses every code,
# as a wrong one.
class User::SignUpsController < ApplicationController
  layout "auth"
  allow_unauthenticated_access
  rate_limit to: 10, within: 3.minutes, only: :update, with: -> { redirect_to new_user_url, alert: "Try again later." }
  before_action -> { redirect_to new_session_path, notice: "Sign-up is by invitation only." unless User::SignUp.open? }

  def edit
  end

  def update
    @one_time_passcode = User::OneTimePasscode.active.find_by(uuid: params[:id], user: nil)

    if @one_time_passcode&.locked_out?
      @one_time_passcode.mark_used!
      redirect_to new_user_path, alert: "Too many attempts. Please start again."
    elsif !@one_time_passcode&.matches_code?(sign_up_params[:user_provided_code])
      @one_time_passcode&.increment!(:attempts)
      flash.now[:alert] = "Invalid code. Please try again."
      render :edit, status: :unprocessable_entity
    else
      @user = User.new(email_address: @one_time_passcode.email_address, **sign_up_params.slice(:first_name, :last_name, :password, :password_confirmation))
      if @user.save
        @one_time_passcode.mark_used!
        start_new_session_for @user
        redirect_to after_authentication_url
      else
        render :edit, status: :unprocessable_entity
      end
    end
  end

  private
    def sign_up_params
      params.expect(sign_up: [ :user_provided_code, :first_name, :last_name, :password, :password_confirmation ])
    end
end
