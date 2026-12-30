class User::AccessToken < ApplicationRecord
  belongs_to :user

  has_secure_token :token

  enum :permission, { read: "read", write: "write" }, default: :read, prefix: true

  validates :name, presence: true

  def self.from_oauth(code: nil, client_id: nil, redirect_uri: nil, code_verifier: nil)
    transaction do
      oauth = User::Oauth.active.where.not(code: nil).lock.find_by(code: code, client_id: client_id, redirect_uri: redirect_uri)

      if oauth&.code_challenge_verified_by?(code_verifier)
        create!(user: oauth.user, name: oauth.client_name, permission: :write).tap { |access_token| oauth.update!(access_token: access_token, code: nil) }
      end
    end
  end

  # Any token reads; only one issued to write writes.
  def allows?(http_method)
    http_method.to_s.upcase.in?(%w[ GET HEAD ]) || permission_write?
  end
end
