# Its owner's alone, under a product only an admin may see, and attached to a record
# of any kind: the resource that proves what a form may set and where a child is reached.
class Note < ApplicationRecord
  belongs_to :owner, class_name: "User"
  belongs_to :product, optional: true
  belongs_to :notable, polymorphic: true, optional: true

  policy everything: :owner

  has_auto_controller sidebar: false
  has_nested_auto_controller Product
end
