class User::Invitation < ApplicationRecord
  EXPIRY = 48.hours

  belongs_to :user, optional: true

  has_secure_token :token

  enum :role, User.roles, default: :member, prefix: true

  # No destroyable_by: the invitations are the record of who was asked in and whether
  # they ever came, so they are never deleted. Expiry retires one instead.
  policy visible_to: :admin, creatable_by: :admin, editable_by: :admin

  has_auto_controller name: "User invitation",
    key_attributes: [ :email_address, :name, :status, :role, :sent ],
    field_groups: { user: [ :email_address, :role ], name: [ :first_name, :last_name ] },
    render_as_badge: [ :status ],
    permit: [ :email_address, :first_name, :last_name, :role ],
    sidebar: { icon: "envelope", group: "Admin" }

  after_create_commit :send_invitation

  def name = [ first_name, last_name ].join(" ")
  def accepted? = accepted_at.present?
  def expired? = created_at < EXPIRY.ago
  def acceptable? = !accepted? && !expired?
  def user_already_exists? = User.active.exists?(email_address:)
  def sent = created_at.strftime("%-d %b %Y")

  def status
    return "accepted" if accepted?
    return "expired" if expired?
    "pending"
  end

  # The status changes with time while the record does not, so the cached table row
  # and the show page's ETag carry it.
  def cache_version = "#{super}-#{status}"

  def self.status_color(status)
    case status
    when "accepted" then :success
    when "expired" then :neutral
    else :warning
    end
  end

  # A new invitation for the same person, with its own token and its own 48 hours.
  # It copies what was asked, never the answer: the acceptance and the user it
  # produced stay with this one, which goes on working until it expires.
  def resend!
    self.class.create!(email_address:, first_name:, last_name:, role:)
  end

  # Locked because two clicks on the same link race: without it both requests read an
  # unaccepted invitation, both build the user, and the loser dies on the email index.
  # The loser now waits, re-reads, and finds its own work already done.
  def accept(password:)
    with_lock do
      return true if accepted? && user&.authenticate(password)
      return refuse("This invitation has already been accepted.") if accepted?
      return refuse("This invitation has expired.") if expired?
      return refuse("That address already has an account.") if user_already_exists?

      self.user = User.build_from_invitation(self, password:)
      # Stamping the acceptance cannot legitimately fail, so let it crash — inside the
      # lock's transaction that rolls the user back with it.
      return true if user.save && update!(accepted_at: Time.current)

      # The password rules live on User, so its complaint is the one worth showing.
      errors.merge!(user.errors)
      false
    end
  end

  private
    # Every refusal says why, so a caller never has to invent the reason.
    def refuse(reason)
      errors.add(:base, reason)
      false
    end

    def send_invitation
      User::InvitationMailer.invite(self).deliver_later
    end
end
