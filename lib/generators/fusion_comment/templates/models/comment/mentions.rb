# A user mentioned in a comment's body gets a Mention, which puts the comment in
# their navbar and sends them an email.
module Comment::Mentions
  extend ActiveSupport::Concern

  included do
    has_many :mentions, dependent: :destroy

    after_save :create_mentions
  end

  class_methods do
    # A mention shows the start of the comment, so only someone who can see the
    # record may be mentioned on it. The picker and the save both ask here.
    def mentionable_on?(record, user)
      !user.try(:deactivated?) && AutoController::Authorizable.viewable?(record, user)
    end
  end

  # A user named in the body who may not be mentioned stays in the text and gets no
  # mention: an error would stop the author editing a comment that names someone
  # who has since lost access. An author who names themselves has nothing to be told.
  def mentioned_users
    users = body.body&.attachables&.grep(User) || []
    users.uniq.without(user).select { |user| self.class.mentionable_on?(commentable, user) }
  end

  private

  def create_mentions
    mentioned_users.each do |user|
      mentions.create_with(mentioner: Current.user || self.user).find_or_create_by!(mentionee: user)
    end
  end
end
