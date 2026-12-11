# Preview all emails at http://localhost:3000/rails/mailers/mention_mailer
class MentionMailerPreview < ActionMailer::Preview
  # Preview this email at http://localhost:3000/rails/mailers/mention_mailer/mentioned
  def mentioned
    MentionMailer.mentioned(Mention.newest_first.first!)
  end
end
