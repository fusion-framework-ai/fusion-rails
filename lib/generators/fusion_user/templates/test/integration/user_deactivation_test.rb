require "test_helper"

# A user who leaves is deactivated: signed out, unable to sign in again, and still the
# author of what they wrote. Only an admin sees the Users page and deactivates.
class UserDeactivationTest < ActionDispatch::IntegrationTest
  setup { @user = users(:one) }

  test "an admin deactivates a user, who is signed out everywhere" do
    @user.sessions.create!
    sign_in_as users(:admin)

    delete admin_user_path(@user)
    assert_redirected_to admin_user_path(@user)
    assert @user.reload.deactivated?
    assert_empty @user.sessions
  end

  test "a deactivated user cannot sign in with a password" do
    @user.deactivate

    post session_path, params: { email_address: @user.email_address, password: "password" }
    assert_response :unprocessable_entity
    assert_nil cookies[:session_id].presence
  end

  test "a deactivated user is sent no passcode, and their old ones are gone" do
    @user.one_time_passcodes.create!
    @user.deactivate

    assert_empty @user.one_time_passcodes
    assert_no_emails do
      post user_one_time_passcodes_path, params: { email_address: @user.email_address }
    end
  end

  test "a deactivated user's access tokens are gone" do
    skip "no access tokens in this app" unless @user.respond_to?(:access_tokens)
    @user.access_tokens.create!(name: "CLI", permission: :read)
    @user.deactivate

    assert_empty @user.access_tokens
  end

  test "a deactivated user's address signs up again as a new user, and the old one stays deactivated" do
    @user.deactivate

    post user_path, params: { user: { email_address: @user.email_address } }
    passcode = User::OneTimePasscode.order(:created_at).last
    assert_nil passcode.user

    assert_difference "User.count" do
      patch user_sign_up_path(passcode), params: { sign_up: { user_provided_code: passcode.code, password: "a long enough password", password_confirmation: "a long enough password" } }
    end
    newcomer = User.active.find_by!(email_address: @user.email_address)
    assert_not_equal @user, newcomer
    assert newcomer.role_member?
    assert @user.reload.deactivated?
  end

  test "an admin cannot deactivate themselves" do
    sign_in_as users(:admin)

    delete admin_user_path(users(:admin))
    assert_not users(:admin).reload.deactivated?
  end

  test "only an admin sees the Users link or opens the page" do
    sign_in_as users(:one)
    get user_dashboard_path
    assert_select "a[href='#{admin_users_path}']", 0
    get admin_users_path
    assert_response :forbidden
    delete admin_user_path(users(:two))
    assert_response :forbidden

    sign_in_as users(:admin)
    get user_dashboard_path
    assert_select "a[href='#{admin_users_path}']", "Users"
    get admin_users_path
    assert_response :success
    get admin_user_path(@user)
    assert_response :success
    assert_select "button", "Deactivate"
  end

  test "the Users page lists deactivated users" do
    @user.deactivate
    sign_in_as users(:admin)

    get admin_users_path
    assert_includes response.body, @user.email_address
  end

  test "the Users page keeps only the users of the role chosen above it" do
    sign_in_as users(:admin)

    get admin_users_path(role: "member")
    assert_includes response.body, @user.email_address

    get admin_users_path(role: "readonly")
    assert_not_includes response.body, @user.email_address
  end

  test "a deactivated user is in no list a member or an admin picks from" do
    @user.deactivate

    assert_not_includes User.for_user(users(:two)), @user
    assert_not_includes User.for_user(users(:admin)), @user
    assert_includes User.for_user(users(:two)), users(:admin)
    assert_not @user.visible_to?(users(:admin))
  end
end
