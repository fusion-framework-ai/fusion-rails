# Defined inside Product, with a top-level controller declared before the nested one:
# the resource that proves a model inside its parent is named as the parent's own,
# that a new child can write to its parent through nested attributes, and that a tab
# whose nested controller draws no list lists the children itself.
class Product::Review < ApplicationRecord
  belongs_to :product
  accepts_nested_attributes_for :product, update_only: true

  policy everything: :admin

  has_auto_controller sidebar: false
  has_nested_auto_controller Product, only: %i[ new create ], permit: [ :name, { product_attributes: [ :name ] } ]
end
