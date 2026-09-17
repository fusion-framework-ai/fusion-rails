require "test_helper"

class User::OneTimePasscodeTest < ActiveSupport::TestCase
  attr_reader :one_time_passcode

  setup do
    @one_time_passcode = users(:one).one_time_passcodes.create!
  end

  test "assignments" do
    assert one_time_passcode.uuid.present?
    assert one_time_passcode.code.present?
    assert one_time_passcode.expires_at.present?
  end

  test "the change log holds the code as ciphertext" do
    logged = one_time_passcode.change_log.last.record_changes["code"]
    assert_not_equal one_time_passcode.code, logged
    assert_equal one_time_passcode.code, User::OneTimePasscode.type_for_attribute("code").deserialize(logged)
  end

  test "matching" do
    assert one_time_passcode.matches_code? one_time_passcode.code
    assert_not one_time_passcode.matches_code? "000000"
  end

  test "marking complete" do
    assert_difference "User::OneTimePasscode.active.count", -1 do
      one_time_passcode.mark_used!
    end
  end

  test "incrementing attempts until locked out" do
    (1..5).each do |attempt|
      assert_not one_time_passcode.locked_out?
      one_time_passcode.increment!(:attempts)
      assert_equal attempt, one_time_passcode.attempts
    end
    assert one_time_passcode.locked_out?
  end

  test "expired" do
    assert_not one_time_passcode.expired?
    travel_to 6.minutes.ago do
      @old_passcode = users(:one).one_time_passcodes.create!(expires_at: 6.days.ago)
      assert_not @old_passcode.expired?
    end
    assert @old_passcode.expired?
  end
end
