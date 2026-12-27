class Organization < ApplicationRecord
  has_many :people, dependent: :destroy
  has_many :products, dependent: :destroy
  has_many :payments, dependent: :destroy
  has_many :contracts, dependent: :destroy
  has_many :loans, dependent: :destroy
  has_many :notes, as: :notable, dependent: :destroy
  has_many :approvals, dependent: :destroy

  policy everything: :anyone

  has_auto_controller searchable: true, api: :simple
  # A replaced show page that picks its own tabs (test/requests/html/tabs_only_test.rb).
  has_auto_controller controller_name: "OrganizationSummariesController", only: %i[show], sidebar: false
end
