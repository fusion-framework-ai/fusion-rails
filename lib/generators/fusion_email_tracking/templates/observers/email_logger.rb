class EmailLogger
  def self.delivered_email(mail)
    OutboundEmail.create!(
      to:            mail.to,
      from:          mail.from,
      mailer_class:  mail["X-Mailer-Class"]&.value,
      mailer_action: mail["X-Mailer-Action"]&.value,
      subject:       mail.subject,
      html_body:     mail.html_part&.body&.to_s,
      text_body:     mail.text_part&.body&.to_s,
      sent_at:       Time.current
    )
  end
end
