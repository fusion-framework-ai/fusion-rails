require "test_helper"

class User::InvitationTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  setup { @invitation = user_invitations(:pending) }

  test "creating an invitation emails the invitee" do
    assert_enqueued_emails 1 do
      User::Invitation.create! email_address: "ringo@example.com",
        first_name: "Ringo", last_name: "Starr", role: :member
    end
  end

  test "the change log keeps the token out, since it accepts the invitation" do
    invitation = User::Invitation.create! email_address: "paul@example.com",
      first_name: "Paul", last_name: "McCartney", role: :member
    assert_equal "[FILTERED]", invitation.change_log.find_by!(action: "created").record_changes["token"]
  end

  test "accepting creates the user, records it, and reports the invitation accepted" do
    assert_difference -> { User.count }, 1 do
      assert @invitation.accept(password: "a-long-enough-password")
    end

    assert @invitation.accepted?
    assert_equal @invitation.email_address, @invitation.user.email_address
    assert @invitation.user.role_member?
  end

  # Resending from an accepted invitation is the case that catches a `dup`: the copy
  # would carry the user and the acceptance, and fail on the unique user index.
  test "resending copies the ask, never the answer" do
    @invitation.accept(password: "a-long-enough-password")

    resent = nil
    assert_enqueued_emails 1 do
      assert_difference -> { User::Invitation.count }, 1 do
        resent = @invitation.resend!
      end
    end

    assert_equal @invitation.slice(:email_address, :first_name, :last_name, :role),
      resent.slice(:email_address, :first_name, :last_name, :role)
    assert_not_equal @invitation.token, resent.token
    assert_nil resent.user
    assert_not resent.accepted?
  end

  test "resending leaves the invitation it repeats working" do
    @invitation.resend!

    assert @invitation.reload.acceptable?
  end

  test "accepting gives the user the names the invitation asked for" do
    @invitation.accept(password: "a-long-enough-password")

    assert_equal [ "Alice", "Smith" ], @invitation.user.values_at(:first_name, :last_name)
  end

  test "an invitation expires after 48 hours" do
    @invitation.update_column :created_at, 47.hours.ago
    assert_not @invitation.expired?
    assert @invitation.acceptable?

    @invitation.update_column :created_at, 49.hours.ago
    assert @invitation.expired?
    assert_not @invitation.acceptable?
  end

  test "an expired invitation cannot be accepted" do
    @invitation.update_column :created_at, 49.hours.ago

    assert_no_difference -> { User.count } do
      assert_not @invitation.accept(password: "a-long-enough-password")
    end
  end

  test "an invitation for an address that already has an account cannot be accepted" do
    User.create! email_address: @invitation.email_address, password: "a-long-enough-password"

    assert_no_difference -> { User.count } do
      assert_not @invitation.accept(password: "a-long-enough-password")
    end
  end

  test "accepting twice with the same password is the double click, not a second user" do
    @invitation.accept(password: "a-long-enough-password")

    assert_no_difference -> { User.count } do
      assert @invitation.accept(password: "a-long-enough-password")
    end
  end

  test "a spent invitation refuses somebody who does not know the password" do
    @invitation.accept(password: "a-long-enough-password")

    assert_not @invitation.accept(password: "a-different-password")
  end

  test "a rejected password records nothing and explains itself" do
    assert_no_difference -> { User.count } do
      assert_not @invitation.accept(password: "short")
    end

    assert_not @invitation.accepted?
    assert_match(/password/i, @invitation.errors.full_messages.to_sentence)
  end

  test "destroying the user leaves the invitation, still accepted" do
    @invitation.accept(password: "a-long-enough-password")

    @invitation.user.destroy!

    assert_nil @invitation.reload.user_id
    assert @invitation.accepted?
  end

  test "status reads pending, then expired, then accepted" do
    assert_equal "pending", @invitation.status

    @invitation.update_column :created_at, 49.hours.ago
    assert_equal "expired", @invitation.status

    @invitation.update_column :created_at, Time.current
    @invitation.accept(password: "a-long-enough-password")
    assert_equal "accepted", @invitation.status
  end
end
