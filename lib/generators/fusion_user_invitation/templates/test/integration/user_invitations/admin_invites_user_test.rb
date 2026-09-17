require "test_helper"

class AdminInvitesUserTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  test "an admin invites somebody and the email goes out" do
    sign_in_as users(:admin)

    get user_invitations_url
    assert_response :success

    assert_enqueued_emails 1 do
      assert_difference -> { User::Invitation.count }, 1 do
        post user_invitations_url, params: { user_invitation: {
          email_address: "ringo@example.com", first_name: "Ringo", last_name: "Starr", role: "member" } }
      end
    end
  end

  test "a member may not see or create invitations" do
    sign_in_as users(:one)

    get user_invitations_url
    assert_response :forbidden

    assert_no_difference -> { User::Invitation.count } do
      post user_invitations_url, params: { user_invitation: {
        email_address: "ringo@example.com", first_name: "Ringo", last_name: "Starr", role: "member" } }
    end
  end

  test "the index shows the invitation's status as a badge" do
    sign_in_as users(:admin)

    get user_invitations_url

    assert_select "span.badge", text: "Pending"
  end

  test "not even an admin may destroy an invitation — the ledger is the paper trail" do
    sign_in_as users(:admin)
    invitation = user_invitations(:pending)

    get user_invitation_url(invitation)
    assert_response :success
    assert_select "a", text: /Delete/i, count: 0

    assert_no_difference -> { User::Invitation.count } do
      delete user_invitation_url(invitation)
    end
    assert_response :forbidden
  end

  test "the sidebar offers invitations to an admin only" do
    sign_in_as users(:admin)
    get user_dashboard_url
    assert_select "a[href=?]", user_invitations_path

    sign_out
    sign_in_as users(:one)
    get user_dashboard_url
    assert_select "a[href=?]", user_invitations_path, count: 0
  end
end
