require "test_helper"

# What a viewer may see of a logged change. A field policy withholds a value in the
# log as it does on the page, encrypted or not; an encrypted value decrypts for a
# viewer the policy allows; and a value logged before its column was encrypted still
# reads.
class ChangeTest < ActiveSupport::TestCase
  # A passcode with a policy: only an admin may read the code or the attempts.
  class GuardedPasscode < User::OneTimePasscode
    policy visible_to: :member, creatable_by: :member, editable_by: :member, destroyable_by: :member do
      field(:code) { visible_to :admin }
      field(:attempts) { visible_to :admin }
    end
  end

  # A passcode that takes a value no column holds, as a form field can.
  class NotedPasscode < User::OneTimePasscode
    attribute :note, :string
  end

  setup do
    Current.user = users(:admin)
    @passcode = GuardedPasscode.create!(user: users(:one))
    @passcode.update!(code: "999999", attempts: 3)
    Current.user = nil
    @update = @passcode.change_log.find_by!(action: "updated")
  end

  test "an attribute no column holds is not logged, though the form sends it back" do
    passcode = NotedPasscode.create!(user: users(:one), note: "Sent by text")
    NotedPasscode.find(passcode.id).update!(note: "Sent by text", attempts: 2)

    assert_not passcode.change_log.find_by!(action: "created").record_changes.key?("note")
    assert_equal %w[ attempts ], passcode.change_log.find_by!(action: "updated").record_changes.keys
  end

  test "every user may view the change log, so a record's page has its Changes tab" do
    assert Change.viewable_by?(users(:one))
    assert Change.viewable_by?(users(:admin))
    assert_not Change.new.editable_by?(users(:admin))
  end

  test "an encrypted, restricted field decrypts for an admin and is withheld from a member" do
    before, after = @update.record_changes["code"]
    assert_equal "999999", @update.value_for("code", after, viewer: users(:admin))
    assert_not_equal "999999", after
    assert_equal "[restricted]", @update.value_for("code", after, viewer: users(:one))
    assert_equal "[restricted]", @update.value_for("code", before, viewer: users(:one))
  end

  test "a restricted field that is not encrypted is withheld too" do
    before, after = @update.record_changes["attempts"]
    assert_equal 3, @update.value_for("attempts", after, viewer: users(:admin))
    assert_equal "[restricted]", @update.value_for("attempts", after, viewer: users(:one))
  end

  test "a destroy logs the code as ciphertext, withheld once the record is gone" do
    id = @passcode.id
    @passcode.destroy!
    # A polymorphic type is the base class's name, however the record was subclassed.
    entry = Change.find_by!(record_type: @passcode.class.polymorphic_name, record_id: id, action: "destroyed")
    logged = entry.record_changes["code"]
    assert_not_equal "999999", logged
    assert_equal "999999", User::OneTimePasscode.type_for_attribute("code").deserialize(logged)
    assert_equal "[restricted]", entry.value_for("code", logged, viewer: users(:admin))
  end

  test "a destroyed record keeps its earlier changes" do
    id = @passcode.id
    @passcode.destroy!
    logged = Change.where(record_type: @passcode.class.polymorphic_name, record_id: id).pluck(:action)
    assert_equal %w[created destroyed updated], logged.sort
  end

  test "a model that skips change tracking logs nothing of its own" do
    # One row for the change, and none for the creation of that row.
    assert_difference "Change.count", 1 do
      Change.create!(record: @passcode, action: "updated", record_changes: {})
    end
  end

  test "a password is logged as changed, never as its digest, and the email address as it is" do
    user = User.create!(email_address: "logged@example.com", password: "a long enough password")
    created = user.change_log.find_by!(action: "created")
    assert_equal "[FILTERED]", created.record_changes["password_digest"]
    assert_equal "logged@example.com", created.record_changes["email_address"]

    user.update!(password: "another long password")
    updated = user.change_log.find_by!(action: "updated")
    assert_equal [ "[FILTERED]", "[FILTERED]" ], updated.record_changes["password_digest"]
  end

  test "a value logged before its column was encrypted still reads" do
    legacy = Change.create!(record: @passcode, action: "updated", record_changes: { "code" => [ "111111", "222222" ] })
    assert_equal "222222", legacy.value_for("code", "222222", viewer: users(:admin))
  end

  test "a changed foreign key shows the names of the records, as the page does" do
    @passcode.update!(user: users(:admin))
    change = @passcode.change_log.find { |logged| logged.record_changes.key?("user_id") }
    before, after = change.record_changes["user_id"]

    assert_equal users(:one).email_address, change.value_for("user_id", before, viewer: users(:admin))
    assert_equal users(:admin).email_address, change.value_for("user_id", after, viewer: users(:admin))
  end

  test "a field since renamed or dropped shows as it was logged" do
    renamed = Change.create!(record: @passcode, action: "updated", record_changes: { "total_amount" => [ "10", "12" ] })
    assert_equal "12", renamed.value_for("total_amount", "12", viewer: users(:admin))
  end

  test "a passcode row written before encryption still reads" do
    quoted = User::OneTimePasscode.connection.quote(@passcode.id)
    User::OneTimePasscode.connection.execute("UPDATE user_one_time_passcodes SET code = '123456' WHERE id = #{quoted}")
    assert_equal "123456", @passcode.reload.code
  end
end
