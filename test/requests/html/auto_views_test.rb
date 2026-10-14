# frozen_string_literal: true

require "dummy_helper"

# A controller of the app's own renders the auto views with has_auto_views, and
# the pages offer only the actions the controller defines.
class HtmlAutoViewsTest < ActionDispatch::IntegrationTest
  setup do
    @user = sign_up
    post session_path, params: { email_address: @user.email_address, password: "a-long-enough-password" }
    @tag = Tag.create!(name: "Rock")
    Tag.create!(name: "Jazz", created_at: 3.days.ago)
  end

  test "the index is the controller's own query in the auto table" do
    get recent_tags_path
    assert_response :ok
    assert_select "h1", text: /Recent tags/
    assert_select "input[name=q][placeholder=?]", "Search recent tags..."
    # Tag has an item partial of its own (test/dummy/app/views/tags/_tag.html.erb), so
    # the index lists cards rather than a table.
    assert_select "main", text: /Rock/
    assert_select "main", text: /Jazz/, count: 0
    assert_select "a", text: /New Recent tag/, count: 0
  end

  test "the show page offers no edit or delete, because the controller has neither" do
    get recent_tag_path(@tag)
    assert_response :ok
    assert_select "h1", text: "Rock"
    assert_select "a", text: "Edit", count: 0
    assert_select "a", text: "Delete", count: 0
  end

  test "the controller is registered for the sidebar, in its group" do
    assert_includes AutoController.sidebar_controllers, RecentTagsController
    assert_equal "Recent", RecentTagsController.sidebar_group
    assert_equal "clock", RecentTagsController.sidebar_icon
  end

  test "an auto controller still offers every action" do
    get tags_path
    assert_select "a", text: /New Tag/, count: 1
    assert_equal %i[index show new create edit update destroy].sort, TagsController.offered_actions.sort
    assert_equal %i[index show], RecentTagsController.offered_actions.sort
  end

  test "a form without an index cancels back to where the user came from" do
    get new_quick_tag_path, headers: { "Referer" => "http://www.example.com/recent_tags" }
    assert_response :ok
    assert_select "a[href=?]", "http://www.example.com/recent_tags", text: "Cancel"

    get new_quick_tag_path
    assert_select "a[href=?]", "/", text: "Cancel"
  end

  test "an option that is not one raises" do
    error = assert_raises(ArgumentError) do
      Class.new(ApplicationController) do
        include AutoController::AutoViewable
        has_auto_views model: Tag, colour: :red
      end
    end
    assert_match(/no colour: option/, error.message)
  end
end
