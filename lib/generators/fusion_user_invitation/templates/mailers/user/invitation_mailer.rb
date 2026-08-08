class User::InvitationMailer < ApplicationMailer
  def invite(invitation)
    @invitation = invitation
    @application_name = Rails.application.class.module_parent_name.titleize
    mail to: invitation.email_address, subject: "You've been invited to #{@application_name}"
  end
end
