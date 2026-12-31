class Product < ApplicationRecord
  belongs_to :organization

  # The policy is the dummy's own, so a refusal has a subject.
  policy visible_to: :admin, creatable_by: :admin, editable_by: :admin, destroyable_by: :admin do
    annotatable_by do
      ruby { |_user| name != "Let It Be" }
      sql { |_user| where.not(name: "Let It Be") }
    end
  end

  has_many :notes, dependent: :destroy
  has_many :reviews, dependent: :destroy

  has_auto_controller key_attributes: [ :name, :sku, :category, :price, :status ], searchable: true, api: :simple, mcp: { only: %i[ index show create update destroy ] }
  # The same products as JSON:API documents (test/requests/api/jsonapi_test.rb).
  has_auto_controller controller_name: "CatalogueItemsController", key_attributes: [ :name, :sku, :category, :price, :status, :organization_id ],
    sidebar: false, api: :jsonapi

  money :price
  enum :category, { goods: "Goods", services: "Services", digital: "Digital", subscription: "Subscription" }
  enum :status, { draft: "Draft", active: "Active", archived: "Archived" }, default: :draft
end
