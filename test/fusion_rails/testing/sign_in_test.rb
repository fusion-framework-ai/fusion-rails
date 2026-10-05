# frozen_string_literal: true

require "test_helper"
require "fusion_rails/testing/sign_in"

class FusionRails::Testing::SignInTest < ActiveSupport::TestCase
  # A test case as Rails' authentication generator leaves it: sign_in_as takes the user.
  class Fixtured
    attr_reader :signed_in

    def users(name) = { jack: "Jack's record" }.fetch(name)
    def sign_in_as(user) = @signed_in = user

    prepend FusionRails::Testing::SignIn
  end

  test "a fixture name resolves to its user" do
    test_case = Fixtured.new
    test_case.sign_in_as :jack
    assert_equal "Jack's record", test_case.signed_in
  end

  test "a user passes through" do
    test_case = Fixtured.new
    test_case.sign_in_as "Jack's record"
    assert_equal "Jack's record", test_case.signed_in
  end
end
