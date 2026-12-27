# Its owner's alone, or an admin's, under an organization that keeps a count of its
# loans, and with no controller of its own: the resource that proves a tab lists and
# counts only what the child's policy shows.
class Loan < ApplicationRecord
  belongs_to :organization, counter_cache: true
  belongs_to :owner, class_name: "User"

  policy everything: %i[ owner admin ]
end
