# frozen_string_literal: true

require "dummy_helper"

# A nested controller renders the model's own views: a partial in app/views/people/
# is on a person's page under an organization as it is on /people.
class HtmlNestedControllerViewsTest < ActionDispatch::IntegrationTest
  setup do
    @user = sign_up
    post session_path, params: { email_address: @user.email_address, password: "a-long-enough-password" }
    @organization = Organization.create!(name: "Apple Corps")
    @person = Person.create!(first_name: "George", last_name: "Harrison", organization: @organization)
  end

  test "the model's partial is rendered on the nested page" do
    get organization_person_path(@organization, @person)
    assert_response :ok
    assert_select "#people-button", "Reassign"
  end

  test "and on the top-level page" do
    get person_path(@person)
    assert_response :ok
    assert_select "#people-button", "Reassign"
  end
end
