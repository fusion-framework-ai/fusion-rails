class MentionMailer < ApplicationMailer
  helper AutoHelper, CommentsHelper

  def mentioned(mention)
    @mention = mention
    @comment = mention.comment
    @author = mention.mentioner_name || "Someone"
    mail to: mention.mentionee_email_address, subject: "#{@author} mentioned you in a comment"
  end
end
