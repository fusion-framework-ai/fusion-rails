require "test_helper"
require "fusion_rails/deprecator"

class DeprecatorTest < ActiveSupport::TestCase
  test "what a release deprecates goes in the next minor release before 1.0, and the next major after" do
    assert_equal "0.2", FusionRails.removal_version("0.1.0.alpha")
    assert_equal "0.5", FusionRails.removal_version("0.4.2")
    assert_equal "2.0", FusionRails.removal_version("1.3.0")
  end

  test "each gem's deprecator names its removal version" do
    assert_equal FusionRails.removal_version(FusionRails::VERSION), FusionRails.deprecator.deprecation_horizon
    assert_equal "fusion-rails", FusionRails.deprecator.gem_name
  end
end
