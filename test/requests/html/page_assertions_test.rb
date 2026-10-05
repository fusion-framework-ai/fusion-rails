# frozen_string_literal: true

require "dummy_helper"
require "fusion_rails/testing"

# The page assertions the gem ships, on the pages the gem renders: the index heads
# itself with a count beside the title, and the assertion still names the title.
class HtmlPageAssertionsTest < ActionDispatch::IntegrationTest
  setup do
    @user = sign_up
    post session_path, params: { email_address: @user.email_address, password: "a-long-enough-password" }
    @organization = Organization.create!(name: "Apple Corps")
  end

  test "the title of an index matches with its count" do
    get organizations_path

    assert_response_success with_title: "Organizations", and_link: "New Organization", to: new_organization_path
    assert_table_row "Apple Corps"
  end

  test "the title of a record's page matches on its own" do
    get organization_path(@organization)

    assert_response_success with_title: "Apple Corps"
  end
end
