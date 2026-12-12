# frozen_string_literal: true

require "dummy_helper"

class ClassificationTest < ActiveSupport::TestCase
  test "the application's initializer names the classifications and their treatments" do
    assert_equal({ personal: :mask, internal: :keep }, FusionClassification.treatments)
  end

  # Nothing here names Person. The application loads its models one at a time in this
  # environment, and when this test runs first, nothing else has named it either.
  test "a model's classification is known without naming the model" do
    assert_equal :mask, FusionClassification.treatment_of(:telephone_number)
    assert_equal :keep, FusionClassification.treatment_of(:title)
    assert_nil FusionClassification.treatment_of(:first_name)
  end

  test "a model refuses a classification the initializer does not name" do
    error = assert_raises(ArgumentError) { Class.new(ApplicationRecord) { classify :name, as: :secret } }

    assert_match "secret is not a classification of this application", error.message
  end
end
