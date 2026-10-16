# frozen_string_literal: true

require "dummy_helper"

# With no user, as in a job or a mailer outside a request, for_user returns nothing,
# except where the policy lets anyone see the records.
class PolicyNoUserScopeTest < ActiveSupport::TestCase
  setup do
    @organization = Organization.create!(name: "Apple Corps")
    @owner = User.create!(email_address: "ringo@example.com", password: "a-long-enough-password", role: :member)
    @product = Product.create!(name: "Abbey Road", organization: @organization)
    @note = Note.create!(name: "Mix", owner: @owner)
  end

  test ":anyone still shows every record" do
    assert_includes Organization.for_user(nil), @organization
  end

  test ":admin, a role and :owner show nothing" do
    assert_empty Product.for_user(nil)
    assert_empty Person.for_user(nil)
    assert_empty Note.for_user(nil)
  end
end
