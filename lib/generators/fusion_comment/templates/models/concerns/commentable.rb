module Commentable
  extend ActiveSupport::Concern

  included do
    # Oldest first: the comments of a record read as a conversation.
    has_many :comments, -> { order(:created_at) }, as: :commentable, dependent: :destroy
  end
end
