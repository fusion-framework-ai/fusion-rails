# frozen_string_literal: true

require "dummy_helper"

# The show page counts each collection on its tabs, so a child added or removed must
# change the page's ETag, though the record's own timestamp does not move.
class HtmlShowETagTest < ActionDispatch::IntegrationTest
  setup do
    user = sign_up
    post session_path, params: { email_address: user.email_address, password: "a-long-enough-password" }
    @organization = Organization.create!(name: "Apple Corps")
  end

  test "an unchanged page answers 304" do
    with_caching do
      get organization_path(@organization)
      get organization_path(@organization), headers: { "If-None-Match" => response.headers["ETag"] }
      assert_response :not_modified
    end
  end

  test "a child added since answers the page again, with the new count" do
    with_caching do
      get organization_path(@organization)
      etag = response.headers["ETag"]
      @organization.people.create!(first_name: "George", last_name: "Harrison")

      get organization_path(@organization), headers: { "If-None-Match" => etag }
      assert_response :ok
      assert_select "[role=tablist] button", text: /People\s*1/
    end
  end

  private
    def with_caching
      store, caching = Rails.cache, ActionController::Base.perform_caching
      Rails.cache = ActiveSupport::Cache::MemoryStore.new
      ActionController::Base.cache_store = Rails.cache
      ActionController::Base.perform_caching = true
      yield
    ensure
      Rails.cache = store
      ActionController::Base.cache_store = store
      ActionController::Base.perform_caching = caching
    end
end
