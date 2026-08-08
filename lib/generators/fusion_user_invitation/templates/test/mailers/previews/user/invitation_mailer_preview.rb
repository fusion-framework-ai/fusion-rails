# Preview all emails at http://localhost:3000/rails/mailers/user/invitation_mailer
class User::InvitationMailerPreview < ActionMailer::Preview
  # Preview this email at http://localhost:3000/rails/mailers/user/invitation_mailer/invite
  def invite
    User::InvitationMailer.invite(User::Invitation.new(
      email_address: "alice@example.com", first_name: "Alice", last_name: "Smith",
      role: :member, token: "previewtoken1234567890"))
  end
end
