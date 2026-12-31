# A child with a nested route, so an invoice's tab loads its lines as a nested index.
class InvoiceLine < ApplicationRecord
  belongs_to :invoice

  policy everything: :member
  has_nested_auto_controllers for_parents: [ Invoice ], mcp: :read_only
end
