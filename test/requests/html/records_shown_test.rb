# frozen_string_literal: true

require "dummy_helper"

# A related record shows as its name, and a tab is offered only where its controller
# would answer.
class HtmlRecordsShownTest < ActionDispatch::IntegrationTest
  setup do
    @user = sign_up(role: :admin)
    post session_path, params: { email_address: @user.email_address, password: "a-long-enough-password" }
    @organization = Organization.create!(name: "Apple Corps")
  end

  test "a related record named in key_attributes shows its name, and a user its email address" do
    product = Product.create!(organization: @organization, name: "White Album", status: :active)
    note = Note.create!(owner: @user, product: product, name: "Set list")

    get note_path(note)
    assert_response :ok
    assert_select "main", text: /ringo@example.com/
    assert_select "main a", text: "White Album"
    assert_no_match(/#&lt;|#<(User|Product)/, response.body)
  end

  test "a tab for a child with no controller of its own shows money as one amount" do
    Payment.create!(organization: @organization, amount: 48)

    get organization_path(@organization)
    assert_select "#tab-payments th", text: "Amount"
    assert_select "#tab-payments", text: /\$48/
    assert_select "#tab-payments th", text: /Amount amount|Amount currency/, count: 0
  end

  test "a child tab's title is a heading" do
    get organization_path(@organization)
    assert_select "#tab-payments h3", text: "Payments"
  end

  test "a nested tab is offered only for a parent in its controller's scope that the user may act for" do
    active = Product.create!(organization: @organization, name: "Abbey Road", status: :active)
    draft = Product.create!(organization: @organization, name: "Get Back")
    refused = Product.create!(organization: @organization, name: "Let It Be", status: :active)

    get product_path(active)
    assert_select "#tab-notes"

    get product_path(draft)
    assert_select "#tab-notes", count: 0

    get product_path(refused)
    assert_select "#tab-notes", count: 0
  end
end
