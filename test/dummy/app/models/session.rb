class Session < ApplicationRecord
  belongs_to :user
  has_many :access_tokens, class_name: "Session::AccessToken", dependent: :destroy

  # What fusion_user adds: a session nobody has used for this long is over.
  INACTIVITY_LIMIT = 2.weeks

  scope :active, -> { where(updated_at: INACTIVITY_LIMIT.ago..) }
end
