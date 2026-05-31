class User::OneTimePasscodeMailer < ApplicationMailer
  def send_code(one_time_passcode)
    @one_time_passcode = one_time_passcode
    @user = one_time_passcode.user
    @code = one_time_passcode.code
    mail to: @user.email_address, subject: "Your sign-in code"
  end
end
