# What a user owes to the invitation that brought them in.
module User::Invitable
  extend ActiveSupport::Concern

  included do
    # Nullify rather than destroy: accepted_at is its own column, so the invitation
    # still reads as accepted once the account it produced is gone.
    has_one :invitation, class_name: "User::Invitation", dependent: :nullify
  end

  class_methods do
    # An app whose users carry more than this widens it here.
    def build_from_invitation(invitation, password:)
      new(email_address: invitation.email_address, first_name: invitation.first_name, last_name: invitation.last_name,
        role: invitation.role, password:)
    end
  end
end
