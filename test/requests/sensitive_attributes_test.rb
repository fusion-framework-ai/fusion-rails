# frozen_string_literal: true

require "dummy_helper"

class SensitiveAttributesOfTheApplicationTest < ActiveSupport::TestCase
  # Nothing here names Person: FusionRails' railtie loads app/models when the application boots.
  test "the application's sensitive attributes are every model's, without naming a model" do
    assert_equal [ :telephone_number ], FusionRails.sensitive_attributes
  end

  test "a model that treats nothing as sensitive has none" do
    assert_empty Organization.sensitive_attributes
  end
end
