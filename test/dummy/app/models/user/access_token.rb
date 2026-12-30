class User::AccessToken < ApplicationRecord
  belongs_to :user

  has_secure_token :token

  enum :permission, { read: "read", write: "write" }, default: :read, prefix: true

  validates :name, presence: true

  def self.from_oauth(**oauth_params)
    transaction do
      oauth = User::Oauth.claim(**oauth_params)
      oauth&.user&.access_tokens&.create!(name: oauth.client_name, permission: :write)&.tap { |access_token| oauth.update!(access_token: access_token) }
    end
  end

  # Any token reads; only one issued to write writes.
  def allows?(http_method)
    http_method.to_s.upcase.in?(%w[ GET HEAD ]) || permission_write?
  end
end
