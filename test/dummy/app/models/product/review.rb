# Defined inside Product, with a top-level controller declared before the nested one:
# the resource that proves a model inside its parent is named as the parent's own.
class Product::Review < ApplicationRecord
  belongs_to :product

  policy everything: :admin

  has_auto_controller sidebar: false
  has_nested_auto_controller Product
end
