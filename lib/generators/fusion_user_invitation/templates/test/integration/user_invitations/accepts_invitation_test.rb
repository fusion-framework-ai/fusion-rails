require "test_helper"

class AcceptsInvitationTest < ActionDispatch::IntegrationTest
  setup { @invitation = user_invitations(:pending) }

  test "an invitee sets a password and lands signed in" do
    get user_invitation_acceptance_url(@invitation.token)

    assert_response :success
    assert_select "h1", "Accept your invitation"
    assert_match @invitation.email_address, response.body

    assert_difference -> { User.count }, 1 do
      post user_invitation_acceptance_url(@invitation.token), params: { password: "a-long-enough-password" }
    end

    assert_redirected_to root_url
    assert @invitation.reload.accepted?
    assert_equal @invitation.user, User.find_by(email_address: @invitation.email_address)

    # Root sends a signed-in person on to their dashboard.
    follow_redirect!
    assert_redirected_to user_dashboard_url
    follow_redirect!
    assert_response :success
  end

  test "an already accepted invitation sends the visitor to sign in" do
    @invitation.accept password: "a-long-enough-password"

    get user_invitation_acceptance_url(@invitation.token)

    assert_redirected_to new_session_url
    assert_match(/already been accepted/i, flash[:notice])
  end

  test "an expired invitation says so and names the remedy" do
    @invitation.update_column :created_at, 49.hours.ago

    get user_invitation_acceptance_url(@invitation.token)

    assert_redirected_to new_session_url
    assert_match(/expired/i, flash[:alert])
  end

  test "an invitation for somebody who already has an account sends them to sign in" do
    User.create! email_address: @invitation.email_address, password: "a-long-enough-password"

    get user_invitation_acceptance_url(@invitation.token)

    assert_redirected_to new_session_url
    assert_match(/already have an account/i, flash[:notice])
  end

  test "too short a password re-renders the page with the reason and creates nobody" do
    assert_no_difference -> { User.count } do
      post user_invitation_acceptance_url(@invitation.token), params: { password: "short" }
    end

    assert_response :unprocessable_entity
    assert_match(/too short|at least/i, response.body)
  end

  test "an unknown token is not found" do
    get user_invitation_acceptance_url("no-such-token")

    assert_response :not_found
  end
end
