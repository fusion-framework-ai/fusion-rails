require "dummy_helper"

# A model defined inside its parent is named as the parent's own: Product::Review
# routes as product_reviews_path, not product_product_reviews_path, and its form
# posts params[:review].
class NestedModelNamesTest < ActionDispatch::IntegrationTest
  setup do
    admin = sign_up("admin@example.com", role: :admin)
    post session_path, params: { email_address: admin.email_address, password: "a-long-enough-password" }
    @product = Product.create!(organization: Organization.create!(name: "Apple Corps"), name: "Abbey Road", status: :active)
  end

  test "the nested routes take the relative name" do
    assert_equal "/products/#{@product.id}/reviews", product_reviews_path(@product)
    assert_not respond_to?(:product_product_reviews_path)
  end

  test "the form posts under the relative name" do
    get new_product_review_path(@product)

    assert_select "form[action='#{product_reviews_path(@product)}'] input[name='review[name]']"
  end

  test "the product's Reviews tab offers a new review under the product" do
    get product_path(@product)

    assert_select "#tab-reviews a[href$='#{new_product_review_path(@product)}']", text: /New review/
  end

  test "the Reviews tab lists the reviews itself, since the nested controller draws no list" do
    @product.reviews.create!(name: "Five stars")

    get product_path(@product)

    assert_select "#tab-reviews turbo-frame[src]", 0
    assert_select "#tab-reviews", text: /Five stars/
  end

  test "a review is created under its product" do
    assert_difference -> { @product.reviews.count }, 1 do
      post product_reviews_path(@product), params: { review: { name: "Five stars" } }
    end
    assert_redirected_to product_path(@product, tab: "reviews")
  end

  test "the top-level route declared first moves to the relative name" do
    review = @product.reviews.create!(name: "Five stars")

    get review_path(review)

    assert_equal "/reviews/#{review.id}", review_path(review)
    assert_response :ok
  end
end
