class EmailLogger
  # Action Mailer calls observers even when perform_deliveries is off and nothing was sent.
  def self.delivered_email(mail)
    return unless mail.perform_deliveries

    OutboundEmail.create!(
      to:            mail.to,
      from:          mail.from,
      mailer_class:  mail["X-Mailer-Class"]&.value,
      mailer_action: mail["X-Mailer-Action"]&.value,
      subject:       mail.subject,
      html_body:     body_of(mail, "text/html"),
      text_body:     body_of(mail, "text/plain"),
      sent_at:       Time.current
    )
  end

  # An email with one part has no html_part or text_part: its body is the one part.
  def self.body_of(mail, mime_type)
    if mail.multipart?
      (mime_type == "text/html" ? mail.html_part : mail.text_part)&.body&.to_s
    elsif (mail.mime_type || "text/plain") == mime_type
      mail.body.to_s
    end
  end
  private_class_method :body_of
end
