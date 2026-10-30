# frozen_string_literal: true

require "dummy_helper"

# Every input on an auto form has a <label for> naming it, so a screen reader
# announces the field and fill_in "Name" finds it.
class HtmlFormLabelsTest < ActionDispatch::IntegrationTest
  setup do
    admin = sign_up("admin@example.com", role: :admin)
    post session_path, params: { email_address: admin.email_address, password: "a-long-enough-password" }
    Organization.create!(name: "Apple Corps")
  end

  test "each field of a new product is named by one label: text, enum, money, text area and select" do
    get new_product_path

    assert_response :ok
    assert_labeled "Name", "product_name"
    assert_labeled "Category", "product_category"
    assert_labeled "Price", "product_price"
    assert_labeled "Description", "product_description"
    assert_labeled "Organization", "product_organization_id"
    assert_every_input_labeled_once
  end

  test "each field of a new person is named by one label, the typeahead and the type included" do
    get new_person_path

    assert_response :ok
    assert_labeled "Type", "person_type"
    assert_labeled "First name", "person_first_name"
    assert_labeled "Manager", css_select("[data-typeahead-target=input]").sole["id"]
    assert_every_input_labeled_once
  end

  private

  def assert_labeled(text, input_id)
    assert_select "label[for=?]", input_id, text: text
    assert_select "##{input_id}", 1
  end

  def assert_every_input_labeled_once
    inputs = css_select("main form input:not([type=hidden]):not([type=submit]), main form select, main form textarea")
    assert inputs.any?
    inputs.each do |input|
      assert input["id"].present?, "#{input["name"] || input.to_html} has no id for a label to name"
      assert_select "label[for=?]", input["id"], 1
    end
  end
end
