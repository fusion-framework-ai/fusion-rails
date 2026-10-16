# frozen_string_literal: true

require "dummy_helper"

# A child model's own _tab partial draws its tab in place of the heading, the New
# button and the list, and is given the parent record. people/_tab.html.erb in the
# dummy app is one.
class HtmlChildTabPartialTest < ActionDispatch::IntegrationTest
  setup do
    @user = sign_up
    post session_path, params: { email_address: @user.email_address, password: "a-long-enough-password" }
    @organization = Organization.create!(name: "Apple Corps")
  end

  test "the partial replaces the tab's contents" do
    get organization_path(@organization)

    assert_select "#tab-people #own-tab", "The people of Apple Corps"
    assert_select "#tab-people h3", 0
  end

  test "a child without its own partial keeps the standard tab" do
    get organization_path(@organization)

    assert_select "#tab-payments h3", "Payments"
  end
end
