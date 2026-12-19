# frozen_string_literal: true

require "dummy_helper"

# A search redraws a frame that holds the rows and the pagination, never the search
# bar, so a response cannot replace the box someone is typing in. The index's count
# follows the search through a Turbo Stream in that frame. The rows frame sits inside
# the collection's frame, which holds the search bar too, and which a record's tab
# loads the nested index into.
class HtmlSearchFrameTest < ActionDispatch::IntegrationTest
  setup do
    apple = Organization.create!(name: "Apple Corps")
    apple.people.create!(first_name: "Ringo", last_name: "Starr")
    apple.people.create!(first_name: "John", last_name: "Lennon")
    @product = Product.create!(organization: apple, name: "Abbey Road", status: :active)
    @product.reviews.create!(name: "Five stars")
    @product.reviews.create!(name: "One star")

    admin = sign_up("admin@example.com", role: :admin)
    post session_path, params: { email_address: admin.email_address, password: "a-long-enough-password" }
  end

  test "the index draws the search bar outside the frame a search redraws" do
    get people_path

    assert_select "input[name=q]", 1
    assert_select "turbo-frame#auto-collection-people-rows" do
      assert_select "input[name=q]", 0
      assert_select "tbody tr", 2
    end
    assert_select "#auto-collection-people-count", "2"
    assert_select "turbo-stream", 0
  end

  test "a search answers with the rows frame and the count it found" do
    get people_path(q: "ringo"), headers: { "Turbo-Frame" => "auto-collection-people-rows" }

    assert_response :ok
    assert_select "turbo-frame#auto-collection-people-rows", 1
    assert_select "turbo-frame#auto-collection-people-rows" do
      assert_select "tbody tr", 1
      assert_select "turbo-stream[action=update][target=auto-collection-people-count] template", "1"
    end
  end

  test "the index draws the collection in the collection's frame" do
    get people_path

    assert_select "turbo-frame#auto-collection-people" do
      assert_select "input[name=q]", 1
      assert_select "turbo-frame#auto-collection-people-rows", 1
    end
  end

  # This collection is never redrawn, so it has no frame.
  test "a tab that draws its collection in the page puts the rows in no frame" do
    get organization_path(Organization.sole)

    assert_select "#tab-products tbody tr", 1
    assert_select "#tab-products turbo-frame", 0
    assert_select "#tab-products input[name=q]", 0
  end

  test "a record's tab loads the nested index into the collection's frame" do
    get product_path(@product)

    assert_select "#tab-reviews turbo-frame#auto-collection-reviews[src='#{product_reviews_path(@product)}']"
  end

  # An app's own tab partial asks for this frame too, as the tab always has.
  test "the collection's frame holds one search bar above the rows frame" do
    get product_reviews_path(@product), headers: { "Turbo-Frame" => "auto-collection-reviews" }

    assert_select "turbo-frame#auto-collection-reviews" do
      assert_select "input[name=q]", 1
      assert_select "turbo-frame#auto-collection-reviews-rows tbody tr", 2
      assert_select "turbo-frame#auto-collection-reviews-rows input[name=q]", 0
    end
  end

  test "a search in the tab redraws only the rows" do
    get product_reviews_path(@product, q: "five"), headers: { "Turbo-Frame" => "auto-collection-reviews-rows" }

    assert_select "turbo-frame#auto-collection-reviews-rows", 1
    assert_select "turbo-frame#auto-collection-reviews-rows" do
      assert_select "input[name=q]", 0
      assert_select "tbody tr", 1
    end
  end

  # Turbo loads a link inside a frame into the frame, and a link in the rows leads to
  # another page, so the frame sends its links to the whole page.
  test "the rows frame sends its links to the whole page" do
    get people_path

    assert_select "turbo-frame#auto-collection-people-rows[target=_top]"
  end
end
