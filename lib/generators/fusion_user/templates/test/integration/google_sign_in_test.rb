require "test_helper"

# Sign in with Google, from the button to the dashboard. Google's token endpoint is
# stubbed, and so is the check of the token's signature, so the suite never calls
# Google.
class GoogleSignInTest < ActionDispatch::IntegrationTest
  include WebMock::API

  # Answers for Google's signature check with the payload a test chooses.
  FakeValidator = Struct.new(:payload) do
    def check(_token, _client_id) = payload
  end

  setup do
    @client_id, @client_secret, @validator = GoogleSignIn.client_id, GoogleSignIn.client_secret, GoogleSignIn::Identity.validator
    GoogleSignIn.client_id, GoogleSignIn.client_secret = "test-client", "test-secret"
    stub_request(:post, GoogleSignIn.token_url).to_return(status: 200, headers: { "Content-Type" => "application/json" },
      body: { access_token: "access", id_token: "signed-by-google" }.to_json)
  end

  teardown do
    GoogleSignIn.client_id, GoogleSignIn.client_secret = @client_id, @client_secret
    GoogleSignIn::Identity.validator = @validator
  end

  test "the sign-in page offers Google once the app has a Google client" do
    get new_session_path
    assert_select "button:not([disabled])", text: /Sign in with Google/
    # Turbo's fetch cannot follow the redirect to Google, so the browser must submit it.
    assert_select "[data-turbo=false] form[action='#{google_sign_in.authorization_path}']"
  end

  test "without a Google client, the button is disabled and the setup hint is for development only" do
    GoogleSignIn.client_id = nil
    get new_session_path
    assert_select "button[disabled]", text: /Sign in with Google/
    assert_select "form[action='#{google_sign_in.authorization_path}']", count: 0
    assert_select "#google_setup_hint", count: 0
  end

  test "an active user signs in with Google" do
    assert_no_difference "User.count" do
      sign_in_with_google users(:one).email_address
    end
    assert_redirected_to root_url
    assert cookies[:session_id].present?
  end

  test "an address with no account gets one, with the name Google gives" do
    assert_difference "User.count" do
      sign_in_with_google "ringo@example.com", given_name: "Ringo", family_name: "Starr"
    end
    ringo = User.find_by!(email_address: "ringo@example.com")
    assert ringo.role_member?
    assert_equal "Ringo Starr", ringo.name
    assert cookies[:session_id].present?
  end

  test "a deactivated user's address signs in as a new user" do
    users(:one).deactivate

    assert_difference "User.count" do
      sign_in_with_google users(:one).email_address
    end
    assert users(:one).reload.deactivated?
  end

  test "an address Google has not verified is refused" do
    assert_no_difference "User.count" do
      sign_in_with_google "ringo@example.com", verified: false
    end
    assert_redirected_to new_session_path
    assert_nil cookies[:session_id].presence
  end

  test "with Google sign-in off, there is no button and the way back refuses" do
    with_settings(enable_google_sign_in: false) do
      get new_session_path
      assert_select "button", text: /Sign in with Google/, count: 0

      sign_in_with_google users(:one).email_address
      assert_redirected_to new_session_path
      assert_nil cookies[:session_id].presence
    end
  end

  test "with direct sign-up off, Google signs in existing users only" do
    with_settings(enable_direct_sign_up: false) do
      sign_in_with_google users(:one).email_address
      assert cookies[:session_id].present?

      delete session_path
      assert_no_difference "User.count" do
        sign_in_with_google "ringo@example.com"
      end
      assert_redirected_to new_session_path
      assert_equal "You don't have an account. Ask an administrator for an invitation.", flash[:google_alert]
    end
  end

  test "Google makes no account outside the allowed domains" do
    with_settings(allowed_sign_up_email_domains: %w[ fusionframe.work ]) do
      assert_no_difference "User.count" do
        sign_in_with_google "ringo@example.com"
      end
      assert_equal "Sign-up is open to addresses at fusionframe.work.", flash[:google_alert]

      assert_difference "User.count" do
        sign_in_with_google "ringo@fusionframe.work"
      end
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

    def sign_in_with_google(email, verified: true, given_name: nil, family_name: nil)
      GoogleSignIn::Identity.validator = FakeValidator.new({ "email" => email, "email_verified" => verified, "sub" => "1",
        "given_name" => given_name, "family_name" => family_name }.compact)

      post google_sign_in.authorization_path, params: { proceed_to: user_google_sign_in_url }
      state = Rack::Utils.parse_query(URI(response.location).query)["state"]
      get google_sign_in.callback_path(code: "from-google", state: state)
      follow_redirect!
    end
end
