require "test_helper"

# The content security policy refuses an inline script that lacks the request's nonce,
# and every inline event handler. Each test opens a page with a different layout and
# checks that it renders nothing the policy would refuse.
class ContentSecurityPolicyTest < ActionDispatch::IntegrationTest
  test "the sign-in page runs under the policy" do
    get new_session_path
    assert_runs_under_the_policy
  end

  test "a signed-in page runs under the policy" do
    sign_in_as users(:admin)

    get user_dashboard_path
    assert_runs_under_the_policy
  end

  test "an auto controller's list and record run under the policy" do
    email = OutboundEmail.create!(to: [ "ringo@example.com" ], from: [ "app@example.com" ], subject: "Hello",
      text_body: "Hello.", sent_at: Time.current)
    sign_in_as users(:admin)

    get outbound_emails_path
    assert_runs_under_the_policy

    get outbound_email_path(email)
    assert_runs_under_the_policy
  end

  test "the jobs run under the policy" do
    sign_in_as users(:admin)

    get "/jobs"
    assert_runs_under_the_policy
  end

  test "production redirects plain HTTP to HTTPS, except the health check" do
    production = Rails.root.join("config/environments/production.rb").read

    assert_match(/^  config\.assume_ssl = true$/, production)
    assert_match(/^  config\.force_ssl = true$/, production)
    assert_match(%r{^  config\.ssl_options = .*"/up"}, production)
  end

  private
    def assert_runs_under_the_policy
      assert_response :success
      nonce = response.headers["Content-Security-Policy"][/script-src 'self' https: 'nonce-([^']+)'/, 1]
      assert nonce, "the policy gives scripts no nonce"

      css_select("script:not([src])").each do |script|
        assert_equal nonce, script["nonce"], "an inline script has no nonce: #{script.text.squish.first(60)}"
      end
      handlers = css_select("*").flat_map { |element| element.attributes.keys.grep(/\Aon/) }
      assert_empty handlers, "the page has inline event handlers"
    end
end
