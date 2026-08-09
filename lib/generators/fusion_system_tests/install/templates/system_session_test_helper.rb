module SystemSessionTestHelper
  # SessionTestHelper writes a signed cookie into the integration-test cookie jar, which
  # a real browser never sees, so a system test has to sign in the way a person does.
  #
  # The password fields do not exist until the panel is opened: it starts closed behind
  # the login-form controller, with "Sign in with password" as the way in. Matching the
  # submit exactly keeps it off the Google button, which shares the words.
  def sign_in_as(user, password: "password")
    user = users(user) if user.is_a?(Symbol)

    visit new_session_url
    click_on "Sign in with password"
    fill_in "Email", with: user.email_address
    fill_in "Password", with: password
    click_on "Sign in", exact: true

    assert_no_current_path new_session_path, wait: 5
    user
  end
end
