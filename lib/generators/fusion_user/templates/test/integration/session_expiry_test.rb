require "test_helper"

class SessionExpiryTest < ActionDispatch::IntegrationTest
  setup { sign_in_as users(:one) }

  test "a session unused for two weeks no longer signs in" do
    travel Session::INACTIVITY_LIMIT + 1.day

    get user_dashboard_path
    assert_redirected_to new_session_path
  end

  test "a session in use stays signed in past two weeks" do
    travel Session::INACTIVITY_LIMIT - 1.day
    get user_dashboard_path
    assert_response :success

    travel Session::INACTIVITY_LIMIT - 1.day
    get user_dashboard_path
    assert_response :success
  end
end
