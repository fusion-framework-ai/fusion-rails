# Its owner's alone, under an active product only an admin may see and annotate, and
# attached to a record of any kind: the resource that proves what a form may set,
# where a child is reached, and when its tab is offered.
class Note < ApplicationRecord
  belongs_to :owner, class_name: "User"
  belongs_to :product, optional: true
  belongs_to :notable, polymorphic: true, optional: true

  policy everything: :owner

  # Saves its parent, as a child that keeps a total on it does.
  after_create_commit { product&.update!(updated_at: Time.current) }

  has_auto_controller sidebar: false, key_attributes: [ :name, :owner, :product ], mcp: :read_only
  has_nested_auto_controller Product,
    parent_scope: ->(products) { products.active }, authorized_by_parent: :annotatable_by, mcp: :read_write
end
