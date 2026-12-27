# Seen by whoever owns a person in its organization: the resource whose policy filters
# by the same column as the page it is on, the parent of a nested index and the status
# a controller's scope: keeps to.
class Contract < ApplicationRecord
  belongs_to :organization

  enum :status, { draft: "draft", signed: "signed" }, default: :draft, prefix: true

  policy do
    visible_to do
      ruby { |user| user.present? && Contract.reachable_by(user).exists?(id) }
      sql { |user| user ? Contract.reachable_by(user) : none }
    end
  end

  has_auto_controller sidebar: false, only: %i[ index show ], scope: -> { Contract.status_signed }, api: :simple
  has_nested_auto_controller Organization, only: %i[ index show ], api: :simple

  # Every contract of the user's organizations, draft or signed. unscoped, so it means
  # that wherever it is called from.
  def self.reachable_by(user)
    unscoped.where(organization_id: Person.where(owner_id: user.id).select(:organization_id), status: statuses.values)
  end
end
