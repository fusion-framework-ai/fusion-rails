class Organization < ApplicationRecord
  has_many :people, dependent: :destroy
  has_many :products, dependent: :destroy

  has_auto_controller searchable: true, api: :simple
end
