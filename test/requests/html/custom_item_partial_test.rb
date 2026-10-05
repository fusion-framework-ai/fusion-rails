# frozen_string_literal: true

require "dummy_helper"

# An app replaces the rows of an index with a partial named after the model. The
# partial is one card among many, so the index lays the cards out in a grid, and
# there is no table to switch to.
class HtmlCustomItemPartialTest < ActionDispatch::IntegrationTest
  setup do
    @user = sign_up
    post session_path, params: { email_address: @user.email_address, password: "a-long-enough-password" }
  end

  test "the partial is rendered for each record, in the grid of the cards view" do
    Tag.create!(name: "Rock")
    Tag.create!(name: "Jazz")

    get tags_path
    assert_response :ok
    assert_select "div.grid[data-search-target=table]" do
      assert_select ".card-title", count: 2
    end
    assert_select "[data-search-target=tableButton]", count: 0
    assert_select "[data-search-target=cardsButton]", count: 0
  end

  test "an index without a partial keeps its table, its cards and the buttons to switch" do
    Organization.create!(name: "Apple Corps")

    get organizations_path
    assert_response :ok
    assert_select "table"
    assert_select "[data-search-target=tableButton]", count: 1
    assert_select "[data-search-target=cardsButton]", count: 1
  end
end
