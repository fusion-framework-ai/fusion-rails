# frozen_string_literal: true

require "dummy_helper"

# The design system page is a development style guide behind the application's
# sign-in. It opens for any signed-in user, with no policy to satisfy.
class HtmlDesignSystemTest < ActionDispatch::IntegrationTest
  test "a signed-in user opens the page" do
    user = sign_up
    post session_path, params: { email_address: user.email_address, password: "a-long-enough-password" }

    get design_system_path
    assert_response :ok
    assert_match(/Design System/i, response.body)
    assert_select "h3", "Color"
    assert_select "h3", "Sidebar item"
  end

  test "an application without relative_time still opens the page, without its section" do
    user = sign_up
    post session_path, params: { email_address: user.email_address, password: "a-long-enough-password" }

    get design_system_path
    assert_response :ok
    assert_select "h3", text: "Relative time", count: 0
  end
end
