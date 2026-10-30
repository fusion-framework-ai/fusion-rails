require "test_helper"

class SignInPageTest < ActionDispatch::IntegrationTest
  test "the password form and the passcode form each give their email field its own id" do
    get new_session_path

    assert_select "form[action=?] label[for=password_email_address]", session_url
    assert_select "form[action=?] input#password_email_address[name=email_address]", session_url
    assert_select "form[action=?] label[for=password_password]", session_url
    assert_select "form[action=?] input#password_password[name=password]", session_url
    assert_select "form[action=?] label[for=passcode_email_address]", user_one_time_passcodes_url
    assert_select "form[action=?] input#passcode_email_address[name=email_address]", user_one_time_passcodes_url

    ids = css_select("[id]").map { |element| element["id"] }
    assert_equal ids.uniq, ids, "every id on the sign-in page is unique"
  end
end
