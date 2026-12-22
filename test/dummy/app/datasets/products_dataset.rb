# An admin's alone, as the products are.
class ProductsDataset < ApplicationDataset
  records Product, -> { where.not(status: :archived) }
  columns :id, :name, :price, :status
end
