# How a user proves who they are: a password, a one-time passcode, a session.
module User::Authenticatable
  extend ActiveSupport::Concern

  included do
    has_secure_password
    has_many :sessions, dependent: :destroy
    has_many :one_time_passcodes, class_name: "User::OneTimePasscode", dependent: :destroy

    normalizes :email_address, with: ->(e) { e.strip.downcase }

    validates :password, length: { minimum: 12 }, allow_nil: true
  end
end
