# Its status is worked out from the records under it and from the clock: the resource
# that proves a lifecycle (test/requests/lifecycle/lifecycle_test.rb).
class Invoice < ApplicationRecord
  has_one :issuance, dependent: :destroy
  has_one :remittance, dependent: :destroy
  has_one :cancellation, dependent: :destroy

  policy everything: :anyone

  lifecycle do
    state :draft, color: :neutral
    state :issued, record: :issuance, from: :draft
    state :overdue, if: :past_due?, scope: -> { where.associated(:issuance).where(due_on: ...Date.current) }, color: :error
    state :remitted, record: :remittance, from: %i[ issued overdue ], color: :success
    state :canceled, record: :cancellation
  end

  has_auto_controller key_attributes: [ :number, :status ], api: :jsonapi

  def past_due? = issuance.present? && due_on&.past?
end
