# Someone signed up with an address that already has an account. Its owner hears
# so, with the way to sign in, and the person signing up learns nothing.
class User::SignUpMailer < ApplicationMailer
  def account_exists(user)
    @user = user
    mail to: user.email_address, subject: "You already have an account"
  end
end
