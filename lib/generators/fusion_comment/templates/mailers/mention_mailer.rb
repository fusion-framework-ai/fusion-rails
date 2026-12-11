class MentionMailer < ApplicationMailer
  helper AutoHelper, CommentsHelper

  def mentioned(mention)
    @mention = mention
    @comment = mention.comment
    @author = mention.mentioner&.name || "Someone"
    mail to: mention.mentionee.email_address, subject: "#{@author} mentioned you in a comment"
  end
end
