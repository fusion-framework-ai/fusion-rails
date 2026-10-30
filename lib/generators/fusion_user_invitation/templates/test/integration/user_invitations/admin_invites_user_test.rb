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

  test "the new invitation form selects member, the role a new user gets" do
    sign_in_as users(:admin)

    get new_user_invitation_url

    assert_select "select[name=?] option[selected]", "user_invitation[role]", count: 1
    assert_select "select[name=?] option[selected][value=member]", "user_invitation[role]"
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

  test "a live invitation offers its link, so an admin can hand it over when the email doesn't land" do
    sign_in_as users(:admin)
    invitation = user_invitations(:pending)

    get user_invitation_url(invitation)

    assert_select "button[data-clipboard-text-value=?]", user_invitation_acceptance_url(invitation.token)
  end

  test "an expired invitation offers a resend but no link, because the link is dead" do
    sign_in_as users(:admin)
    invitation = user_invitations(:pending)
    invitation.update_column :created_at, 49.hours.ago

    get user_invitation_url(invitation)

    assert_select "button[data-clipboard-text-value=?]", user_invitation_acceptance_url(invitation.token), count: 0
    assert_select "form[action=?][method=post]", user_invitation_resend_path(invitation)
  end

  test "an accepted invitation offers neither: that person is already in" do
    sign_in_as users(:admin)
    invitation = user_invitations(:pending)
    invitation.accept(password: "a-long-enough-password")

    get user_invitation_url(invitation)

    assert_select "button[data-clipboard-text-value=?]", user_invitation_acceptance_url(invitation.token), count: 0
    assert_select "form[action=?]", user_invitation_resend_path(invitation), count: 0
  end

  test "resending asks the same person in again, and says so" do
    sign_in_as users(:admin)
    invitation = user_invitations(:pending)

    assert_enqueued_emails 1 do
      assert_difference -> { User::Invitation.count }, 1 do
        post user_invitation_resend_url(invitation)
      end
    end

    assert_redirected_to user_invitations_path
    assert_equal "Invitation resent to #{invitation.email_address}.", flash[:notice]
    assert invitation.reload.acceptable?, "the original goes on working until it expires"
  end

  test "a member may not resend" do
    sign_in_as users(:one)

    assert_no_difference -> { User::Invitation.count } do
      post user_invitation_resend_url(user_invitations(:pending))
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
