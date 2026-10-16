require "test_helper"
require "rake"

# Rows written before fusion-rails 0.22.0 hold the values the change log now filters.
# bin/rails fusion_change:filter rewrites them.
class FusionChangeFilterTest < ActiveSupport::TestCase
  setup do
    Rails.application.load_tasks unless Rake::Task.task_defined?("fusion_change:filter")
    Rake::Task["fusion_change:filter"].reenable

    @user = users(:one)
    @created = Change.create!(record: @user, action: "created",
      record_changes: { "email_address" => @user.email_address, "password_digest" => "$2a$12$digest" })
    @updated = Change.create!(record: @user, action: "updated",
      record_changes: { "password_digest" => [ "$2a$12$old", "$2a$12$new" ] })
  end

  test "an old row's password digest is filtered, and its email address kept" do
    assert_output(/Filtered 2 change log rows/) { Rake::Task["fusion_change:filter"].invoke }

    assert_equal "[FILTERED]", @created.reload.record_changes["password_digest"]
    assert_equal @user.email_address, @created.record_changes["email_address"]
    assert_equal [ "[FILTERED]", "[FILTERED]" ], @updated.reload.record_changes["password_digest"]
  end

  test "a second run changes nothing" do
    capture_io { Rake::Task["fusion_change:filter"].invoke }
    Rake::Task["fusion_change:filter"].reenable

    assert_output(/Filtered 0 change log rows/) { Rake::Task["fusion_change:filter"].invoke }
  end
end
