class User::OneTimePasscode < ApplicationRecord
  # A sign-in's passcode belongs to its user. A sign-up's is sent to an address that
  # may have no user yet, and proves the person owns it.
  belongs_to :user, optional: true

  normalizes :email_address, with: ->(e) { e.strip.downcase }
  validates :email_address, format: { with: URI::MailTo::EMAIL_REGEXP }, unless: :user

  MAX_ATTEMPTS = 5
  TTL = 5.minutes

  attribute :user_provided_code

  # Found by uuid and compared in Ruby, never queried, so plain (non-deterministic)
  # encryption is right. The change log holds its ciphertext, not the code.
  encrypts :code

  before_create :generate_uuid_and_code_and_set_expiration

  scope :active, -> { where(used_at: nil).where("expires_at > ?", Time.current) }

  def to_param
    uuid
  end

  def recipient
    user&.email_address || email_address
  end

  def expired?
    expires_at <= Time.current
  end

  def used?
    used_at.present?
  end

  def locked_out?
    attempts >= MAX_ATTEMPTS
  end

  def mark_used!
    update_column(:used_at, Time.current)
  end

  def matches_code?(user_provided_code)
    ActiveSupport::SecurityUtils.secure_compare(code, user_provided_code.to_s.strip)
  end

  private
    def generate_uuid_and_code_and_set_expiration
      self.uuid = SecureRandom.uuid
      self.code = SecureRandom.random_number(10**6).to_s.rjust(6, "0")
      self.expires_at = TTL.from_now
    end
end
