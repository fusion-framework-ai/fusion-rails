class UsersController < ApplicationController
  layout "auth", only: %i[ new create ]
  allow_unauthenticated_access only: %i[ new create ]
  rate_limit to: 10, within: 3.minutes, only: :create, with: -> { redirect_to new_user_url, alert: "Try again later." }
  before_action :require_open_sign_up, only: %i[ new create ]

  # The app's root: a signed-in person lands on their dashboard. An app with a home
  # of its own changes the redirect, or the root route itself.
  def show
    redirect_to user_dashboard_path
  end

  def new
    @user = User.new
  end

  # Signing up starts with the address: a code goes to it, and the next page takes
  # the code, a name and a password. An address that already has an account is sent
  # a note to sign in instead, and the same page follows, so it never says which
  # addresses are taken. Either way the page shows the address, from the session,
  # so a typo can be seen.
  def create
    @user = User.new(params.expect(user: [ :email_address ]))

    if !User::SignUp.allowed?(@user.email_address)
      @user.errors.add(:base, User::SignUp.domain_refusal)
      render :new, status: :unprocessable_entity
    elsif (existing = User.active.find_by(email_address: @user.email_address))
      session[:sign_up_email_address] = @user.email_address
      User::SignUpMailer.account_exists(existing).deliver_later
      redirect_to edit_user_sign_up_path(SecureRandom.uuid)
    elsif (passcode = User::OneTimePasscode.new(email_address: @user.email_address)).save
      session[:sign_up_email_address] = @user.email_address
      User::OneTimePasscodeMailer.send_code(passcode).deliver_later
      redirect_to edit_user_sign_up_path(passcode)
    else
      @user.errors.add(:email_address, "is not an email address")
      render :new, status: :unprocessable_entity
    end
  end

  private
    # With direct sign-up turned off, an invitation is the only way in.
    def require_open_sign_up
      redirect_to new_session_path, notice: "Sign-up is by invitation only." unless User::SignUp.open?
    end
end
