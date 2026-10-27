require "test_helper"

# Signing up proves the address: a code goes to it, and the account is made only
# with that code and a password.
class SignUpTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  PASSWORD = "a long enough password"

  test "a new address gets a code, and the code, a name and a password make the account" do
    assert_emails 1 do
      post user_path, params: { user: { email_address: "ringo@example.com" } }
    end
    passcode = User::OneTimePasscode.order(:created_at).last
    assert_redirected_to edit_user_sign_up_path(passcode)

    assert_difference "User.count" do
      patch user_sign_up_path(passcode), params: { sign_up: { user_provided_code: passcode.code,
        first_name: "Ringo", last_name: "Starr", password: PASSWORD, password_confirmation: PASSWORD } }
    end
    assert_redirected_to root_url
    assert cookies[:session_id].present?
    ringo = User.find_by!(email_address: "ringo@example.com")
    assert ringo.authenticate(PASSWORD)
    assert_equal "Ringo Starr", ringo.name
  end

  test "without the code, no account is made" do
    post user_path, params: { user: { email_address: "ringo@example.com" } }
    passcode = User::OneTimePasscode.order(:created_at).last

    assert_no_difference "User.count" do
      patch user_sign_up_path(passcode), params: { sign_up: { user_provided_code: "000000", password: PASSWORD, password_confirmation: PASSWORD } }
    end
    assert_response :unprocessable_entity
    assert_equal 1, passcode.reload.attempts
  end

  test "an address with an account is told so by email, gets no code, and sees the same page" do
    user = users(:one)

    assert_emails 1 do
      post user_path, params: { user: { email_address: user.email_address } }
    end
    assert_equal "You already have an account", ActionMailer::Base.deliveries.last.subject
    assert_no_difference "User::OneTimePasscode.count" do
      post user_path, params: { user: { email_address: user.email_address } }
    end
    follow_redirect!
    assert_response :success
    assert_select "h1", "Create your account"

    assert_no_difference "User.count" do
      patch request.path.delete_suffix("/edit"), params: { sign_up: { user_provided_code: "123456", password: PASSWORD, password_confirmation: PASSWORD } }
    end
    assert_response :unprocessable_entity
    assert user.reload.authenticate("password")
  end

  test "a used code cannot make a second account" do
    post user_path, params: { user: { email_address: "ringo@example.com" } }
    passcode = User::OneTimePasscode.order(:created_at).last
    patch user_sign_up_path(passcode), params: { sign_up: { user_provided_code: passcode.code, password: PASSWORD, password_confirmation: PASSWORD } }

    assert_no_difference "User.count" do
      patch user_sign_up_path(passcode), params: { sign_up: { user_provided_code: passcode.code, password: PASSWORD, password_confirmation: PASSWORD } }
    end
    assert_response :unprocessable_entity
  end

  test "the code and the password stay out of the log" do
    post user_path, params: { user: { email_address: "ringo@example.com" } }
    passcode = User::OneTimePasscode.order(:created_at).last
    patch user_sign_up_path(passcode), params: { sign_up: { user_provided_code: passcode.code, password: PASSWORD, password_confirmation: PASSWORD } }

    assert_equal "[FILTERED]", request.filtered_parameters.dig("sign_up", "user_provided_code")
    assert_equal "[FILTERED]", request.filtered_parameters.dig("sign_up", "password")
  end

  test "with direct sign-up off, the sign-up pages refuse and the sign-in page offers none" do
    with_settings(enable_direct_sign_up: false) do
      get new_user_path
      assert_redirected_to new_session_path

      assert_no_emails do
        post user_path, params: { user: { email_address: "ringo@example.com" } }
      end
      assert_redirected_to new_session_path

      get new_session_path
      assert_select "a[href='#{new_user_path}']", 0
    end
  end

  test "an address outside the allowed domains is refused, and one inside gets a code" do
    with_settings(allowed_sign_up_email_domains: %w[ fusionframe.work hellowave.co.uk ]) do
      assert_no_emails do
        post user_path, params: { user: { email_address: "ringo@example.com" } }
      end
      assert_response :unprocessable_entity
      assert_includes response.body, "Sign-up is open to addresses at fusionframe.work and hellowave.co.uk."

      assert_no_emails do
        post user_path, params: { user: { email_address: "ringo@mail.fusionframe.work" } }
      end
      assert_response :unprocessable_entity

      assert_emails 1 do
        post user_path, params: { user: { email_address: "Ringo@FusionFrame.work" } }
      end
      assert_response :redirect
    end
  end

  private
    # Changes config.fusion_user for one test.
    def with_settings(**settings)
      config = Rails.configuration.fusion_user
      before = settings.keys.to_h { |key| [ key, config[key] ] }
      settings.each { |key, value| config[key] = value }
      yield
    ensure
      before.each { |key, value| config[key] = value }
    end
end
