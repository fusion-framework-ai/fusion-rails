# frozen_string_literal: true

require "dummy_helper"

# A lifecycle on a model, against the dummy's Invoice: the status it works out, the
# scope of each state, the guard on each state record, and the declarations it refuses.
class LifecycleTest < ActiveSupport::TestCase
  setup do
    @draft = Invoice.create!(number: "INV-1")
    @issued = Invoice.create!(number: "INV-2", due_on: 30.days.from_now).tap { it.create_issuance! }
    @overdue = Invoice.create!(number: "INV-3", due_on: 2.days.ago).tap { it.create_issuance! }
    @remitted = Invoice.create!(number: "INV-4", due_on: 2.days.ago).tap { it.create_issuance! && it.create_remittance! }
    @canceled = Invoice.create!(number: "INV-5").tap { it.create_issuance! && it.create_cancellation! }
  end

  test "a record is in the last state that holds for it" do
    assert_equal %w[ draft issued overdue remitted canceled ], [ @draft, @issued, @overdue, @remitted, @canceled ].map(&:status)
  end

  test "a state record not yet saved is a state not yet entered" do
    @draft.build_issuance

    assert_equal "draft", @draft.status
  end

  test "each state is a scope of the records in it, and of no other" do
    assert_equal [ @draft ], Invoice.draft.to_a
    assert_equal [ @issued ], Invoice.issued.to_a
    assert_equal [ @overdue ], Invoice.overdue.to_a
    assert_equal [ @remitted ], Invoice.remitted.to_a
    assert_equal [ @canceled ], Invoice.canceled.to_a
  end

  test "a state's scope chains, and takes the preloads of the relation it filters" do
    assert_equal [ @overdue ], Invoice.where(number: %w[ INV-1 INV-3 ]).overdue.includes(:issuance, :remittance).to_a
    assert_equal 1, Invoice.issued.or(Invoice.draft).where(number: "INV-2").count
  end

  test "a state record is refused when its parent is in none of the states it follows" do
    remittance = Invoice::Remittance.new(invoice: @draft)

    assert_not remittance.save
    assert_equal [ "Invoice is draft. It can be remitted only when it is issued or overdue." ], remittance.errors.full_messages
    assert_equal "draft", @draft.reload.status
  end

  test "a state record is refused when its parent has already entered the state" do
    second = Invoice::Issuance.new(invoice: Invoice.find(@issued.id))

    assert_not second.valid?
    assert_equal [ "Invoice is issued. It can be issued only when it is draft." ], second.errors.full_messages
  end

  test "a second record for a state, built through its parent, is refused and leaves the first in place" do
    issuance = @issued.issuance
    invoice = Invoice.find(@issued.id)

    assert_raises(ActiveRecord::RecordInvalid) { invoice.create_issuance! }
    assert_not_predicate invoice.create_issuance, :persisted?
    assert_not invoice.build_issuance.save
    assert_equal [ issuance ], Invoice::Issuance.where(invoice: @issued).to_a
    assert_equal issuance, invoice.issuance
    assert_equal "issued", invoice.status
  end

  test "a state record built through its parent is saved with the parent" do
    @draft.build_issuance
    @draft.save!

    assert_equal "issued", Invoice.find(@draft.id).status
  end

  test "a state record built with a new parent is checked against the first state" do
    assert_predicate Invoice::Issuance.new(invoice: Invoice.new(number: "INV-6")), :valid?
    assert_not_predicate Invoice::Remittance.new(invoice: Invoice.new(number: "INV-7")), :valid?
  end

  test "a state with no from: is entered from any state" do
    assert_predicate Invoice::Cancellation.new(invoice: @draft), :valid?
    assert_predicate Invoice::Cancellation.new(invoice: @remitted), :valid?
  end

  test "the cache version carries the status, which a state record changes and the row does not" do
    before = @draft.cache_version
    @draft.create_issuance!

    assert_equal @draft.updated_at, Invoice.find(@draft.id).updated_at
    assert_not_equal before, Invoice.find(@draft.id).cache_version
  end

  test "each state colors its badge, and a state with no color is :info" do
    assert_equal %i[ neutral info error success info ], %w[ draft issued overdue remitted canceled ].map { Invoice.status_color(it) }
  end

  test "a status_color of the model's own wins, and reaches the lifecycle's with super" do
    model = Class.new(Invoice) do
      def self.status_color(status) = status == "draft" ? :warning : super
    end

    assert_equal %i[ warning success ], %w[ draft remitted ].map { model.status_color(it) }
  end

  test "lifecycle with no block reads the declaration, and a model with none has none" do
    assert_equal :status, Invoice.lifecycle.attribute
    assert_equal %w[ draft issued overdue remitted canceled ], Invoice.lifecycle.states.map(&:name)
    assert_equal %w[ issued overdue ], Invoice.lifecycle["remitted"].from
    assert_equal %i[ issuance remittance cancellation ], Invoice.lifecycle.records
    assert_nil Organization.lifecycle
  end

  test "the status takes the name the declaration gives it" do
    model = billing_model do
      lifecycle(:payment_state) do
        state :unbilled
        state :billed, record: :issuance
      end
    end

    assert_equal %w[ unbilled billed ], [ @draft, @issued ].map { model.find(it.id).payment_state }
    assert_equal [ @draft.id ], model.unbilled.where(number: %w[ INV-1 INV-2 ]).pluck(:id)
  end

  test "a declaration that cannot work is refused when the model loads" do
    {
      "declares no state" => proc { lifecycle { } },
      "state :draft is the first, where every record starts, so it takes only color:" => proc { lifecycle { state :draft, record: :issuance } },
      "state :draft is declared twice" => proc { lifecycle { state :draft; state :draft, record: :issuance } },
      "state :issued needs record:, or if: for one record and scope: for many" => proc { lifecycle { state :draft; state :issued, if: :issued? } },
      "state :issued takes record:, or if: and scope:, not both" => proc { lifecycle { state :draft; state :issued, record: :issuance, if: :issued? } },
      "state :late takes from: only with record:" => proc { lifecycle { state :draft; state :late, if: :late?, scope: -> { all }, from: :draft } },
      "state :paid needs has_one :payment, declared above lifecycle" => proc { lifecycle { state :draft; state :paid, record: :payment } },
      "state :issued names from: :approved, which is not a state listed above it" => proc { lifecycle { state :draft; state :issued, record: :issuance, from: :approved } },
      "state :issued names from: :issued, which is not a state listed above it" => proc { lifecycle { state :draft; state :issued, record: :issuance, from: %i[ draft issued ] } },
      "state :all needs the scope Billing.all, and Billing already has a method of that name" => proc { lifecycle { state :all } }
    }.each do |message, declaration|
      error = assert_raises(ArgumentError) { billing_model(&declaration) }
      assert_includes error.message, "Billing: lifecycle #{message}"
    end
  end

  test "a model declares one lifecycle" do
    error = assert_raises(ArgumentError) { Class.new(Invoice) { lifecycle { state :draft } } }

    assert_match "lifecycle is already declared", error.message
  end

  private
    # A model of its own on the invoices table, so a declaration under test leaves
    # Invoice's as it is.
    def billing_model(&declaration)
      Class.new(ApplicationRecord) do
        self.table_name = "invoices"
        def self.name = "Billing"
        has_one :issuance, class_name: "Invoice::Issuance", foreign_key: :invoice_id
        class_eval(&declaration)
      end
    end
end
