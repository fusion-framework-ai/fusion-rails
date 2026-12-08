# frozen_string_literal: true

require "dummy_helper"

# A child whose nested controller only creates it, such as an approval, shows through
# its parent's own attributes. Its create route shares the list's address, which no
# GET answers, so the parent offers neither a tab nor a list's URL for it.
class HtmlCreateOnlyChildTest < ActionDispatch::IntegrationTest
  setup do
    @user = sign_up
    @organization = Organization.create!(name: "Apple Corps")
    @organization.approvals.create!
  end

  test "the parent has no tab for the child" do
    post session_path, params: { email_address: @user.email_address, password: "a-long-enough-password" }

    get organization_path(@organization)

    assert_response :ok
    assert_select "#tab-approvals", 0
    assert_select "#tab-people"
  end

  test "creating the child returns to the parent without naming a tab" do
    post session_path, params: { email_address: @user.email_address, password: "a-long-enough-password" }

    post organization_approvals_path(@organization)

    assert_redirected_to organization_path(@organization)
  end

  test "the parent's JSON gives no URL for the child's list" do
    get organization_path(@organization), headers: bearer(@user), as: :json

    assert_response :ok
    assert_not response.parsed_body.key?("approvals_url")
    assert_equal organization_people_url(@organization), response.parsed_body["people_url"]
  end
end
