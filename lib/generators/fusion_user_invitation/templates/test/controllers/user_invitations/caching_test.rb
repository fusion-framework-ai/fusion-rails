require "test_helper"

class UserInvitations::CachingTest < ActionDispatch::IntegrationTest
  # Caching is off in the test environment, so the row cache is switched on here, or
  # the fault this guards cannot happen.
  setup do
    @perform_caching = ActionController::Base.perform_caching
    @cache_store = ActionController::Base.cache_store
    ActionController::Base.perform_caching = true
    ActionController::Base.cache_store = ActiveSupport::Cache::MemoryStore.new

    @invitation = user_invitations(:pending)
    sign_in_as users(:admin)
  end

  teardown do
    ActionController::Base.perform_caching = @perform_caching
    ActionController::Base.cache_store = @cache_store
  end

  test "a row cached while the invitation was pending does not outlive the expiry" do
    get user_invitations_url
    assert_select "tr", text: /#{@invitation.email_address}.*Pending/mi

    travel 49.hours
    get user_invitations_url

    assert_select "tr", text: /#{@invitation.email_address}.*Expired/mi
  end
end
