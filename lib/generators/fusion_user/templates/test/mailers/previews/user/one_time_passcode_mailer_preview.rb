# Preview all emails at http://localhost:3000/rails/mailers/user/one_time_passcode_mailer
class User::OneTimePasscodeMailerPreview < ActionMailer::Preview
  # Preview this email at http://localhost:3000/rails/mailers/user/one_time_passcode_mailer/send_code
  def send_code
    user = User.new(email_address: "preview@example.com")
    otp = User::OneTimePasscode.new(user: user, code: "123456", expires_at: 5.minutes.from_now)
    User::OneTimePasscodeMailer.send_code(otp)
  end
end
