class User::OneTimePasscodeMailer < ApplicationMailer
  def send_code(one_time_passcode)
    @one_time_passcode = one_time_passcode
    @code = one_time_passcode.code
    # A sign-up's code goes to an address with no user yet.
    @purpose = one_time_passcode.user ? "sign-in" : "sign-up"
    mail to: one_time_passcode.recipient, subject: "Your #{@purpose} code"
  end
end
