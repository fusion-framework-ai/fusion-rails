# frozen_string_literal: true

require "dummy_helper"

# A record's breadcrumb names it as its links do: its name, title, label or email
# address, whichever it has, and its model and id only when it has none.
class AutoBreadcrumbLabelTest < ActiveSupport::TestCase
  setup do
    @view = OrganizationsController.new.view_context
    @organization = Organization.create!(name: "Apple Corps")
  end

  test "a record with a name is named by it" do
    assert_equal "Apple Corps", @view.breadcrumb_label(@organization)
  end

  test "a record with only an email address is named by that" do
    user = User.create!(email_address: "ringo@example.com", password: "a-long-enough-password")
    assert_equal "ringo@example.com", @view.breadcrumb_label(user)
  end

  test "a record with none of them is named by its model and id" do
    payment = Payment.create!(organization: @organization)
    assert_equal "Payment #{payment.id}", @view.breadcrumb_label(payment)
  end
end
