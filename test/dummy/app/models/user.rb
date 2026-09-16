class User < ApplicationRecord
  has_secure_password
  has_many :sessions, dependent: :destroy
  has_many :access_tokens, class_name: "User::AccessToken", dependent: :destroy

  normalizes :email_address, with: ->(e) { e.strip.downcase }

  # prefix: avoids colliding with ActiveRecord's reserved `readonly?`.
  enum :role, { admin: "admin", member: "member", readonly: "readonly" }, default: :member, prefix: true
  role_hierarchy admin: %i[member], member: %i[readonly]

  def admin? = role_admin?
end
