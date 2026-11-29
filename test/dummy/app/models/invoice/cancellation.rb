class Invoice::Cancellation < ApplicationRecord
  belongs_to :invoice

  policy everything: :anyone

  has_nested_auto_controller Invoice, only: %i[ new create ], permit: []
end
