# frozen_string_literal: true

require "test_helper"
require "fusion_rails/sensitive_attributes"

class SensitiveAttributesTest < ActiveSupport::TestCase
  test "a model treats attributes as sensitive, one or several in a line" do
    supplier = model { treat_as_sensitive :bank_bsb, "bank_account_number" }

    assert_equal [ :bank_bsb, :bank_account_number ], supplier.sensitive_attributes
  end

  test "two lines add up, and an attribute named twice is there once" do
    supplier = model do
      treat_as_sensitive :bank_bsb, :bank_account_number
      treat_as_sensitive :bank_account_name, :bank_bsb
    end

    assert_equal [ :bank_bsb, :bank_account_number, :bank_account_name ], supplier.sensitive_attributes
  end

  test "a model that says nothing has no sensitive attributes" do
    assert_empty model { }.sensitive_attributes
  end

  test "a subclass has its parent's sensitive attributes, and its own stay its own" do
    parent = model { treat_as_sensitive :first_name }
    child = Class.new(parent) { treat_as_sensitive :bank_bsb }

    assert_equal [ :first_name, :bank_bsb ], child.sensitive_attributes
    assert_equal [ :first_name ], parent.sensitive_attributes
    assert_equal [ :first_name ], Class.new(parent).sensitive_attributes
  end

  test "a subclass has what its parent treats as sensitive after the subclass has loaded" do
    parent = model { treat_as_sensitive :first_name }
    child = Class.new(parent) { treat_as_sensitive :bank_bsb }
    parent.treat_as_sensitive :address

    assert_equal [ :first_name, :address, :bank_bsb ], child.sensitive_attributes
  end

  private
    def model(&declarations)
      Class.new do
        include FusionRails::SensitiveAttributes
        class_eval(&declarations)
      end
    end
end
