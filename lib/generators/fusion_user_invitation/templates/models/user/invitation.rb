class User::Invitation < ApplicationRecord
  EXPIRY = 48.hours

  belongs_to :user, optional: true

  has_secure_token :token

  enum :role, User.roles, prefix: true

  # No destroyable_by: the invitations are the record of who was asked in and whether
  # they ever came, so they are never deleted. Expiry retires one instead.
  policy do
    visible_to :admin
    editable_by :admin
  end

  has_auto_controller name: "User invitation",
    key_attributes: [ :email_address, :name, :status, :role ],
    field_groups: { user: [ :email_address, :role ], name: [ :first_name, :last_name ] },
    render_as_badge: [ :status ],
    permit: [ :email_address, :first_name, :last_name, :role ],
    sidebar: { icon: "envelope", group: "Admin" }

  after_create_commit :send_invitation

  def name = [ first_name, last_name ].join(" ")
  def accepted? = accepted_at.present?
  def expired? = created_at < EXPIRY.ago
  def acceptable? = !accepted? && !expired?
  def user_already_exists? = User.exists?(email_address:)

  def status
    return "accepted" if accepted?
    return "expired" if expired?
    "pending"
  end

  def self.status_color(status)
    case status
    when "accepted" then :success
    when "expired" then :neutral
    else :warning
    end
  end

  # Locked because two clicks on the same link race: without it both requests read an
  # unaccepted invitation, both build the user, and the loser dies on the email index.
  # The loser now waits, re-reads, and finds its own work already done.
  #
  # The name goes no further than the email greeting — where it lands is the app's
  # decision, not this one's.
  def accept(password:)
    with_lock do
      return true if accepted? && user&.authenticate(password)
      return refuse("This invitation has already been accepted.") if accepted?
      return refuse("This invitation has expired.") if expired?
      return refuse("That address already has an account.") if user_already_exists?

      # What an invited user is built from is User's to decide — it is the app's file,
      # and an app whose users carry more than an address widens it there.
      self.user = User.build_from_invitation(self, password: password)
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
