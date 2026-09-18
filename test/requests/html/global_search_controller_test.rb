# frozen_string_literal: true

require "dummy_helper"

# The global search page and the dropdown the navbar's search box fills.
class HtmlGlobalSearchControllerTest < ActionDispatch::IntegrationTest
  setup do
    @apple = Organization.create!(name: "Apple Corps")
    user = sign_up
    post session_path, params: { email_address: user.email_address, password: "a-long-enough-password" }
  end

  test "the dropdown lists groups for the navbar's frame, and the page lists them in full" do
    get fusion_global_search_path(q: "apple"), headers: { "Turbo-Frame" => "fusion_global_search_results" }
    assert_response :ok
    assert_select "turbo-frame#fusion_global_search_results"
    assert_match "Apple Corps", response.body
    assert_match "See all results", response.body

    get fusion_global_search_path(q: "apple")
    assert_response :ok
    assert_match 'Results for "apple"', response.body
    assert_match "Apple Corps", response.body
  end

  test "a member is not shown records a resource's policy withholds" do
    @apple.products.create!(name: "Abbey Road", status: "active")

    get fusion_global_search_path(q: "abbey")
    assert_response :ok
    assert_no_match "Abbey Road", response.body
  end

  test "no query and no result each say so" do
    get fusion_global_search_path
    assert_match "Start typing", response.body

    get fusion_global_search_path(q: "zzz")
    assert_match 'No results for "zzz"', response.body
  end
end
