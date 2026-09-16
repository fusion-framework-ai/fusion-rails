class User::AccessToken < ApplicationRecord
  belongs_to :user

  has_secure_token :token

  enum :permission, { read: "read", write: "write" }, default: :read, prefix: true

  validates :name, presence: true

  # Any token reads; only one issued to write writes.
  def allows?(http_method)
    http_method.to_s.upcase.in?(%w[ GET HEAD ]) || permission_write?
  end
end
