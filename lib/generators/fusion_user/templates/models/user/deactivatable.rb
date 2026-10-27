# A user who leaves is deactivated, not deleted: they can no longer sign in, and what
# they wrote keeps them as its author. A deactivated user is never reactivated; a
# person who comes back signs up, or is invited, as a new user with the same address.
module User::Deactivatable
  extend ActiveSupport::Concern

  included do
    scope :active, -> { where(deactivated_at: nil) }

    # An address belongs to one active user. A deactivated user keeps theirs, so what
    # they wrote still shows it, and the address is free to sign up again.
    validates :email_address, uniqueness: { conditions: -> { active } }
  end

  def deactivated? = deactivated_at.present?

  # Signs them out everywhere and takes away every way back in.
  def deactivate
    transaction do
      sessions.destroy_all
      one_time_passcodes.delete_all
      access_tokens.delete_all if respond_to?(:access_tokens)
      update!(deactivated_at: Time.current)
    end
  end
end
