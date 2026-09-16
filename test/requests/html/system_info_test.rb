# frozen_string_literal: true

require "dummy_helper"

# Every show page ends with a folded System Information panel holding the id and the
# timestamps, whether the details sit on the page itself or in a Details tab.
class HtmlSystemInfoTest < ActionDispatch::IntegrationTest
  setup do
    @user = sign_up
    post session_path, params: { email_address: @user.email_address, password: "a-long-enough-password" }
  end

  test "a record without key attributes shows the panel under its details" do
    tag = Tag.create!(name: "Rock")

    get tag_path(tag)
    assert_response :ok
    assert_system_info_for tag
  end

  test "a record with key attributes shows the panel in its details tab" do
    organization = Organization.create!(name: "Apple Corps")
    person = Person.create!(first_name: "Ringo", last_name: "Starr", organization: organization)

    get person_path(person)
    assert_response :ok
    assert_select "#tab-details" do
      assert_system_info_for person
    end
  end

  private

  def assert_system_info_for(record)
    assert_select "details.collapse summary", text: /System Information/
    assert_select "dl" do
      assert_select "dt", text: "ID"
      assert_select "dd span.font-mono", text: record.id.to_s
      assert_select "dt", text: "Created at"
      assert_select "dd span", text: record.created_at.strftime("%b %d, %Y at %H:%M")
      assert_select "dt", text: "Updated at"
    end
  end
end
