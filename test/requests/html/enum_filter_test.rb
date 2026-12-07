# frozen_string_literal: true

require "dummy_helper"

# The dropdowns above an index, one for each enum of the model, keep only the records
# that hold the value chosen. An index of the app's own filters through the same method.
class HtmlEnumFilterTest < ActionDispatch::IntegrationTest
  setup do
    user = sign_up(role: :admin)
    post session_path, params: { email_address: user.email_address, password: "a-long-enough-password" }
    organization = Organization.create!(name: "Apple Corps")
    @abbey_road = Product.create!(organization:, name: "Abbey Road", status: :active, category: :goods)
    @get_back = Product.create!(organization:, name: "Get Back", category: :services)
  end

  test "the index offers a dropdown for each enum" do
    get products_path
    assert_select "select[name=status] option[value=active]"
    assert_select "select[name=category] option[value=services]"
  end

  test "a value chosen in a dropdown keeps only the records that hold it" do
    get products_path(status: "active")
    assert_match "Abbey Road", response.body
    assert_no_match "Get Back", response.body
  end

  test "values chosen in two dropdowns must both hold" do
    get products_path(status: "draft", category: "services")
    assert_match "Get Back", response.body

    get products_path(status: "active", category: "services")
    assert_no_match "Abbey Road", response.body
    assert_no_match "Get Back", response.body
  end

  test "an index of the app's own filters as the auto index does" do
    filtered = AutoController.filter_in_scope(Product, Product.all, ActionController::Parameters.new(status: "draft", q: "ignored"))
    assert_equal [ @get_back ], filtered.to_a
    assert_equal Product.all.to_a.sort_by(&:id), AutoController.filter_in_scope(Product, Product.all, ActionController::Parameters.new(status: "")).to_a.sort_by(&:id)
  end
end
