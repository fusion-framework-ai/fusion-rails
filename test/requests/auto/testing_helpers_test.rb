# frozen_string_literal: true

require "dummy_helper"
require "fusion_rails/testing"

# The one require an application's test helper carries gives every test the
# policy assertions as well as the page ones.
class TestingHelpersTest < ActiveSupport::TestCase
  test "a test case can assert a policy is consistent with no require or include of its own" do
    assert_respond_to self, :assert_policy_consistent
    assert_policy_consistent Organization, :visible_to, users: [ User.new(role: :member) ], records: Organization.all
  end
end
