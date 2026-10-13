require "test_helper"

class OutboundEmailsTest < ActionDispatch::IntegrationTest
  test "an admin reads the email the application has sent" do
    sign_in_as users(:admin)

    get outbound_emails_url
    assert_response :success
  end

  test "a member may not read the email the application has sent" do
    sign_in_as users(:one)

    get outbound_emails_url
    assert_response :forbidden
  end
end
