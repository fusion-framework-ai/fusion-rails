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
  end
end
