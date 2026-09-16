# frozen_string_literal: true

require "dummy_helper"

# The HTML half of the actions the JSON branches were added to.
class HtmlPeopleTest < ActionDispatch::IntegrationTest
  setup do
    @user = sign_up
    post session_path, params: { email_address: @user.email_address, password: "a-long-enough-password" }
    @organization = Organization.create!(name: "Apple Corps")
  end

  test "a browser still lists, creates, updates and destroys" do
    get people_path
    assert_response :ok

    post people_path, params: { person: { first_name: "Ringo", last_name: "Starr", organization_id: @organization.id } }
    person = Person.last
    assert_redirected_to person_path(person)
    follow_redirect!
    assert_response :ok

    patch person_path(person), params: { person: { first_name: "Richard" } }
    assert_redirected_to person_path(person)
    assert_equal "Richard", person.reload.first_name

    patch person_path(person), params: { person: { organization_id: nil } }
    assert_response :unprocessable_entity

    delete person_path(person)
    assert_redirected_to people_path
    assert_not Person.exists?(person.id)
  end
end
