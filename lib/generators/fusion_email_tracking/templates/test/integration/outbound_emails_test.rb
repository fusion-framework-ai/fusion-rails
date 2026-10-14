require "test_helper"

class OutboundEmailsTest < ActionDispatch::IntegrationTest
  test "an admin reads the email the application has sent" do
    sign_in_as users(:admin)

    get outbound_emails_url
    assert_response :success
    assert_sidebar_link "Outbound emails", to: outbound_emails_path
  end

  test "an email's body is shown without its scripts" do
    email = OutboundEmail.create!(to: [ "ringo@example.com" ], from: [ "app@example.com" ], subject: "Hello",
      html_body: %(<p>Hello.</p><script>alert(1)</script><img src="x" onerror="alert(2)">), sent_at: Time.current)
    text = OutboundEmail.create!(to: [ "ringo@example.com" ], from: [ "app@example.com" ], subject: "Plain",
      text_body: "<script>alert(3)</script>", sent_at: Time.current)
    sign_in_as users(:admin)

    get outbound_email_url(email)
    assert_select "main p", "Hello."
    assert_select "main script", 0
    assert_select "main [onerror]", 0

    get outbound_email_url(text)
    assert_includes response.body, "&lt;script&gt;alert(3)&lt;/script&gt;"
  end

  test "a member may not read the email the application has sent" do
    sign_in_as users(:one)

    get outbound_emails_url
    assert_response :forbidden
  end
end
