# frozen_string_literal: true

require "test_helper"

class FusionClassificationModelTest < ActiveSupport::TestCase
  setup do
    @treatments = FusionClassification.treatments
    FusionClassification.reset
    FusionClassification.treatments = { pii: :mask, financial: :mask, internal: :keep }
  end

  teardown do
    FusionClassification.reset
    FusionClassification.treatments = @treatments
  end

  test "a model classifies its attributes, one or several in a line" do
    supplier = model { classify :abn, :trading_name, as: :internal }

    assert_equal({ abn: [ :internal ], trading_name: [ :internal ] }, supplier.classified_attributes)
  end

  test "an attribute can be of several classifications, given together or in two lines" do
    together = model { classify :bank_account_name, as: %i[ pii financial ] }
    apart = model do
      classify :bank_account_name, as: :pii
      classify :bank_account_name, as: :financial
    end

    assert_equal [ :pii, :financial ], together.classified_attributes[:bank_account_name]
    assert_equal [ :pii, :financial ], apart.classified_attributes[:bank_account_name]
  end

  test "a subclass inherits its parent's classifications, and its own stay its own" do
    parent = model { classify :first_name, as: :pii }
    child = Class.new(parent) { classify :bank_bsb, as: :financial }

    assert_equal [ :first_name, :bank_bsb ], child.classified_attributes.keys
    assert_equal [ :first_name ], parent.classified_attributes.keys
    assert_equal [ :first_name ], Class.new(parent).classified_attributes.keys
  end

  test "a classification the application does not have is refused, with the ones it has" do
    error = assert_raises(ArgumentError) { model { classify :abn, as: :finacial } }

    assert_equal "finacial is not a classification of this application. " \
      "config.fusion_classification.treatments has pii, financial, and internal.", error.message
  end

  test "a treatment that is not one of Fusion's is refused" do
    error = assert_raises(ArgumentError) { FusionClassification.treatments = { pii: :encrypt } }

    assert_equal "encrypt is not a treatment of a classification. The treatments are keep and mask.", error.message
  end

  test "an attribute is masked when any of its classifications is, in any model" do
    model { classify :address, as: :internal }
    model { classify :address, as: :pii }
    model { classify :trading_name, as: :internal }

    assert_equal :mask, FusionClassification.treatment_of(:address)
    assert_equal :keep, FusionClassification.treatment_of("trading_name")
    assert_nil FusionClassification.treatment_of(:created_at)
    assert_equal [ :address ], FusionClassification.attributes_treated(:mask)
    assert_equal [ :trading_name ], FusionClassification.attributes_treated(:keep)
  end

  test "the models not loaded yet are loaded before a treatment is answered, once" do
    loads = 0
    FusionClassification.loader = lambda do
      loads += 1
      model { classify :abn, as: :financial }
    end

    assert_equal :mask, FusionClassification.treatment_of(:abn)
    assert_equal :mask, FusionClassification.treatment_of(:abn)
    assert_equal 1, loads
  ensure
    FusionClassification.loader = nil
  end

  private
    def model(&declarations)
      Class.new do
        include FusionClassification::Model
        class_eval(&declarations)
      end
    end
end
