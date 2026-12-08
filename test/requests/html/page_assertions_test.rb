# frozen_string_literal: true

require "dummy_helper"
require "fusion_rails/testing"

# The page, link and form assertions the gem ships, on the pages the gem renders.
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

  test "a record's page loads the rows of its tabs, and keeps the page as the response" do
    product = sign_in_as_admin_with_a_product

    get product_path(product)

    assert_response_success with_title: "Abbey Road"
    assert_child_tab "Reviews", count: 0
  end

  test "a record's page whose tab cannot load its rows fails" do
    product = sign_in_as_admin_with_a_product
    get product_path(product)
    product.destroy!

    failure = assert_raises(Minitest::Assertion) { assert_response_success with_title: "Abbey Road" }

    assert_match %r{frame, from /products/\S+, answered 404}, failure.message
  end

  test "a record's page has its links, its tabs and none of what it does not offer" do
    Person.create!(first_name: "Brian", last_name: "Epstein", organization: @organization)
    get organization_path(@organization)

    assert_link "Edit", to: edit_organization_path(@organization)
    assert_no_link to: secrets_path
    assert_child_tab "People", count: 1
  end

  test "an index has its rows and none that are not there" do
    get organizations_path

    assert_table_row "Apple Corps"
    assert_no_table_row "Northern Songs"
  end

  test "a form has its fields, its options and its button" do
    get new_person_path

    assert_form_field type: "text", with_name: "person[first_name]"
    assert_no_form_field with_name: "person[id]"
    assert_select_field "person[organization_id]", with_options: [ "Apple Corps" ]
    assert_submit_button "Create Person", to: people_path
    assert_no_submit_button to: organizations_path
  end

  test "a form that does not save shows its errors" do
    admin = sign_up("george@example.com", role: :admin)
    post session_path, params: { email_address: admin.email_address, password: "a-long-enough-password" }

    post products_path, params: { product: { name: "Wonderwall" } }

    assert_response :unprocessable_entity
    assert_form_error "Organization must exist"
  end

  private

  def sign_in_as_admin_with_a_product
    admin = sign_up("george@example.com", role: :admin)
    post session_path, params: { email_address: admin.email_address, password: "a-long-enough-password" }
    Product.create!(organization: @organization, name: "Abbey Road", status: :active)
  end
end
