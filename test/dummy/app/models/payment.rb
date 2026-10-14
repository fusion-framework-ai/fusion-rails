# Money under an organization, with no controller of its own: the tab that lists it
# reads its columns.
class Payment < ApplicationRecord
  belongs_to :organization

  policy everything: :anyone

  money :amount
end
