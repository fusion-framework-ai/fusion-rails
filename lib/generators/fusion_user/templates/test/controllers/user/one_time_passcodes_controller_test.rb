require "test_helper"

class User::OneTimePasscodesControllerTest < ActionDispatch::IntegrationTest
  test "create sends a code and redirects for a known user" do
    assert_emails 1 do
      assert_difference "User::OneTimePasscode.active.count" do
        post user_one_time_passcodes_path, params: { email_address: users(:one).email_address }
      end
    end

    assert_redirected_to edit_user_one_time_passcode_path(users(:one).one_time_passcodes.order(:created_at).last)
    assert_equal "We sent a 6-digit code to your email.", flash[:notice]

    follow_redirect!
    assert_select "h1", "We emailed you a code"
  end

  test "create still redirects for an unknown email without sending a code" do
    assert_no_emails do
      post user_one_time_passcodes_path, params: { email_address: "unknown@example.com" }
    end

    assert_response :redirect
    assert_equal "We sent a 6-digit code to your email.", flash[:notice]

    follow_redirect!
    assert_select "h1", "We emailed you a code"
  end

  test "edit renders the code entry form for an active passcode" do
    get edit_user_one_time_passcode_path(user_one_time_passcodes(:active))
    assert_response :success
  end

  test "edit renders form for an expired passcode" do
    get edit_user_one_time_passcode_path(user_one_time_passcodes(:expired))
    assert_response :success
    assert_select "h1", "We emailed you a code"
  end

  test "edit renders form for a nonexistent uuid" do
    get edit_user_one_time_passcode_path("nonexistent")
    assert_response :success
    assert_select "h1", "We emailed you a code"
  end

  test "update with correct code signs the user in" do
    otp = user_one_time_passcodes(:active)

    patch user_one_time_passcode_path(otp), params: {
      user_one_time_passcode: { user_provided_code: "123456" }
    }

    assert_redirected_to root_url
    assert cookies[:session_id].present?
    assert otp.reload.used?
  end

  test "the code typed in stays out of the log" do
    patch user_one_time_passcode_path(user_one_time_passcodes(:active)), params: {
      user_one_time_passcode: { user_provided_code: "123456" }
    }

    assert_not_includes request.filtered_parameters.to_s, "123456"
  end

  test "update with wrong code re-renders edit and increments attempts" do
    otp = user_one_time_passcodes(:active)

    patch user_one_time_passcode_path(otp), params: {
      user_one_time_passcode: { user_provided_code: "000000" }
    }

    assert_response :unprocessable_entity
    assert_equal 1, otp.reload.attempts
  end

  test "update with a malformed code answers 400" do
    patch user_one_time_passcode_path(user_one_time_passcodes(:active)), params: { user_one_time_passcode: "123456" }

    assert_response :bad_request
  end

  test "update with missing passcode redirects" do
    patch user_one_time_passcode_path("nonexistent"), params: {
      user_one_time_passcode: { user_provided_code: "123456" }
    }

    assert_response :unprocessable_entity
    assert_equal "Invalid code. Please try again.", flash[:alert]
  end

  test "update with expired passcode redirects" do
    otp = user_one_time_passcodes(:expired)

    patch user_one_time_passcode_path(otp), params: {
      user_one_time_passcode: { user_provided_code: otp.code }
    }

    assert_redirected_to new_session_path
    assert_equal "Code expired or not found. Please try again.", flash[:alert]
  end

  test "update with a code already used redirects without signing in" do
    otp = user_one_time_passcodes(:active)
    otp.mark_used!

    patch user_one_time_passcode_path(otp), params: {
      user_one_time_passcode: { user_provided_code: "123456" }
    }

    assert_redirected_to new_session_path
    assert_equal "Code expired or not found. Please try again.", flash[:alert]
    assert cookies[:session_id].blank?
  end

  test "update locks out after too many failed attempts" do
    otp = user_one_time_passcodes(:active)

    User::OneTimePasscode::MAX_ATTEMPTS.times do
      patch user_one_time_passcode_path(otp), params: {
        user_one_time_passcode: { user_provided_code: "000000" }
      }
      assert_response :unprocessable_entity
    end

    assert_equal User::OneTimePasscode::MAX_ATTEMPTS, otp.reload.attempts

    patch user_one_time_passcode_path(otp), params: {
      user_one_time_passcode: { user_provided_code: "000000" }
    }

    assert_redirected_to new_session_path
    assert_equal "Too many attempts. Please request a new code.", flash[:alert]
    assert otp.reload.used?
  end
end
