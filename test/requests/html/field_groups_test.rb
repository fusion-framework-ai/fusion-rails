# frozen_string_literal: true

require "dummy_helper"

# The form shows a field group only when it has something to edit.
class HtmlFieldGroupsTest < ActionDispatch::IntegrationTest
  setup do
    @user = sign_up
    post session_path, params: { email_address: @user.email_address, password: "a-long-enough-password" }
  end

  test "a group with no permitted attribute is left off the form" do
    get new_label_path
    assert_response :ok
    assert_select "form", text: /Label/
    assert_select "form", text: /History/, count: 0
  end
end
