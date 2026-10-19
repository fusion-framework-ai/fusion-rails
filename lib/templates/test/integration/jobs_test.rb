require "test_helper"

class JobsTest < ActionDispatch::IntegrationTest
  test "an admin opens the jobs" do
    sign_in_as users(:admin)

    get "/jobs"
    assert_response :success
  end

  test "a member may not open the jobs" do
    sign_in_as users(:one)

    get "/jobs"
    assert_response :forbidden
  end
end
