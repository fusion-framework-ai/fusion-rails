# frozen_string_literal: true

require "dummy_helper"

# A replaced show page renders the tabs it names and no Details tab.
class HtmlTabsOnlyTest < ActionDispatch::IntegrationTest
  setup do
    @user = sign_up
    post session_path, params: { email_address: @user.email_address, password: "a-long-enough-password" }
    @organization = Organization.create!(name: "Apple Corps")
  end

  test "only the named tabs, without Details" do
    get organization_summary_path(@organization)
    assert_response :ok
    assert_equal [ "People" ], css_select("[role=tablist] button").map { it.text.strip.sub(/\s*\d+\z/, "") }
  end

  test "the default page keeps its tabs" do
    get organization_path(@organization)
    tabs = css_select("[role=tablist] button").map { it.text.strip.sub(/\s*\d+\z/, "") }
    assert_includes tabs, "People"
  end
end
