# Created from a button on its organization, and shown through the organization rather
# than listed: the resource that proves a child whose nested controller only creates it
# has no tab on its parent, and no list's URL in the parent's JSON.
class Organization::Approval < ApplicationRecord
  belongs_to :organization

  policy everything: :anyone

  has_nested_auto_controller Organization, only: %i[ create ], permit: [], mcp: :write_only
end
