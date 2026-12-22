require_relative "../application_system_test_case"

# Turbo submits the sign-in form with fetch, which can't follow a redirect to another
# hostname, so the browser has to go to the companion service itself. The app under test is
# at 127.0.0.1, which makes localhost another hostname.
class SigningInTest < ApplicationSystemTestCase
  setup do
    @companion_services = Rails.configuration.fusion_user.companion_services
  end

  teardown { Rails.configuration.fusion_user.companion_services = @companion_services }

  test "a user who signs in with a password on the way arrives at the service" do
    visit new_session_url
    Rails.configuration.fusion_user.companion_services = {
      reports: { return_to: "http://localhost:#{URI(current_url).port}/up", secret: "reports-secret" }
    }

    visit companion_service_sign_in_url("reports", code_challenge: "from-the-service")
    assert_current_path new_session_path
    sign_in_as :one

    assert_current_path %r{\Ahttp://localhost:\d+/up\?code=\w+\z}, url: true
  end
end
