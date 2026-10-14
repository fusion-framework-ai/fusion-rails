# frozen_string_literal: true

require "dummy_helper"

class HtmlMoneyFieldTest < ActionDispatch::IntegrationTest
  setup do
    @user = sign_up("admin@example.com", role: :admin)
    post session_path, params: { email_address: @user.email_address, password: "a-long-enough-password" }
    @organization = Organization.create!(name: "Apple Corps")
  end

  test "a price that is not an amount re-renders the form with the error and the text as typed" do
    assert_no_difference -> { Product.count } do
      post products_path, params: { product: { name: "Drum kit", sku: "DK-1", price: "abc", organization_id: @organization.id } }
    end

    assert_response :unprocessable_entity
    assert_includes response.body, "Price is not an amount"
    assert_select "input[name='product[price]'][value='abc']"
  end

  test "a price corrected after the error saves" do
    product = @organization.products.create!(name: "Drum kit", sku: "DK-1", price: Money.new("12.50", "USD"))

    patch product_path(product), params: { product: { price: "abc" } }
    assert_response :unprocessable_entity
    assert_equal Money.new("12.50", "USD"), product.reload.price

    patch product_path(product), params: { product: { price: "$14.00" } }
    assert_redirected_to product_path(product)
    assert_equal Money.new("14", "USD"), product.reload.price
  end
end
