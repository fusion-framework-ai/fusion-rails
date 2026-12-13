# frozen_string_literal: true

require "test_helper"

class FusionClassificationModelTest < ActiveSupport::TestCase
  setup do
    @treatments = FusionClassification.treatments
    FusionClassification.reset
    FusionClassification.treatments = { personal: :mask, financial: :mask, internal: :keep }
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
    together = model { classify :bank_account_name, as: %i[ personal financial ] }
    apart = model do
      classify :bank_account_name, as: :personal
      classify :bank_account_name, as: :financial
    end

    assert_equal [ :personal, :financial ], together.classified_attributes[:bank_account_name]
    assert_equal [ :personal, :financial ], apart.classified_attributes[:bank_account_name]
  end

  test "a subclass inherits its parent's classifications, and its own stay its own" do
    parent = model { classify :first_name, as: :personal }
    child = Class.new(parent) { classify :bank_bsb, as: :financial }

    assert_equal [ :first_name, :bank_bsb ], child.classified_attributes.keys
    assert_equal [ :first_name ], parent.classified_attributes.keys
    assert_equal [ :first_name ], Class.new(parent).classified_attributes.keys
  end

  test "a subclass inherits what its parent classifies after the subclass has loaded" do
    parent = model { classify :first_name, as: :personal }
    child = Class.new(parent) { classify :bank_bsb, as: :financial }
    parent.classify :address, :bank_bsb, as: :personal

    assert_equal({ first_name: [ :personal ], address: [ :personal ], bank_bsb: [ :personal, :financial ] }, child.classified_attributes)
  end

  test "a classification the application does not have is refused, with the ones it has" do
    error = assert_raises(ArgumentError) { model { classify :abn, as: :finacial } }

    assert_equal "finacial is not a classification of this application. " \
      "config.fusion_classification.treatments has personal, financial, and internal.", error.message
  end

  test "a treatment that is not one of Fusion's is refused, and so is none" do
    error = assert_raises(ArgumentError) { FusionClassification.treatments = { personal: :encrypt } }

    assert_equal ":encrypt is not a treatment of a classification. The treatments are keep and mask.", error.message

    error = assert_raises(ArgumentError) { FusionClassification.treatments = { personal: nil } }

    assert_equal "nil is not a treatment of a classification. The treatments are keep and mask.", error.message
  end

  test "an attribute is masked when any of its classifications is, in any model" do
    model { classify :address, as: :internal }
    model { classify :address, as: :personal }
    model { classify :trading_name, as: :internal }

    assert_equal :mask, FusionClassification.treatment_of(:address)
    assert_equal :keep, FusionClassification.treatment_of("trading_name")
    assert_nil FusionClassification.treatment_of(:created_at)
    assert_equal [ :address ], FusionClassification.attributes_treated(:mask)
    assert_equal [ :trading_name ], FusionClassification.attributes_treated("keep")
  end

  test "an application that names no classification has none, and a model can use none" do
    FusionClassification.treatments = {}
    error = assert_raises(ArgumentError) { model { classify :abn, as: :internal } }

    assert_equal "internal is not a classification of this application. config.fusion_classification.treatments has none.", error.message
    assert_nil FusionClassification.treatment_of(:abn)
    assert_empty FusionClassification.attributes_treated(:mask)
  end

  private
    def model(&declarations)
      Class.new do
        include FusionClassification::Model
        class_eval(&declarations)
      end
    end
end
