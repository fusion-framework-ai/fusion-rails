# frozen_string_literal: true

require "dummy_helper"
require "action_view/testing/resolvers"

# A tab lists and counts the records the child's policy shows the user, whether its
# rows come from a nested controller or are drawn with the page.
class HtmlTabPolicyTest < ActionDispatch::IntegrationTest
  setup do
    @user = sign_up
    @other = sign_up("george@example.com")
    @organization = Organization.create!(name: "Apple Corps")
    @organization.loans.create!(name: "Mixing desk", owner: @user)
    @organization.loans.create!(name: "Mellotron", owner: @other)
    @organization.loans.create!(name: "Harpsichord", owner: @other)
  end

  test "a tab drawn with the page lists only the records the user may see" do
    sign_in @user
    get organization_path(@organization)

    assert_select "#tab-loans", text: /Mixing desk/
    assert_select "#tab-loans", text: /Mellotron|Harpsichord/, count: 0
  end

  test "the count beside a tab is of those records, though the parent keeps a count of all" do
    sign_in @user
    get organization_path(@organization)

    assert_equal 3, @organization.reload.loans_count
    assert_equal "1", tab_count("Loans")
  end

  test "a tab with a nested controller counts only the records its list shows" do
    @organization.contracts.create!(name: "Audition", status: :signed)
    sign_in @user
    get organization_path(@organization)

    assert_equal "0", tab_count("Contracts")
  end

  test "a user the policy shows every record to gets the parent's own count" do
    sign_in sign_up("brian@example.com", role: :admin)
    # A figure the table doesn't hold, so only the column can have answered.
    @organization.update_column(:loans_count, 12)
    get organization_path(@organization)

    assert_equal "12", tab_count("Loans")
    assert_select "#tab-loans", text: /Mellotron/
  end

  test "a page the user holds is stale once its tab would list another record" do
    mellotron = @organization.loans.find_by!(name: "Mellotron")
    mixing_desk = @organization.loans.find_by!(name: "Mixing desk")

    sign_in @user
    with_caching do
      assert_stale_after { mixing_desk.update!(name: "Console") }
      assert_stale_after { @organization.loans.create!(name: "Tape machine", owner: @user) }
      # As many as before, and one of them another: the timestamps don't tell.
      assert_stale_after do
        mixing_desk.update_columns(owner_id: @other.id)
        mellotron.update_columns(owner_id: @user.id)
      end
      assert_select "#tab-loans", text: /Mellotron/
      assert_select "#tab-loans", text: /Console/, count: 0
    end
  end

  test "a page the user holds is current while nothing it shows has changed" do
    sign_in @user
    with_caching do
      get organization_path(@organization)
      get organization_path(@organization), headers: { "If-None-Match" => response.headers["ETag"] }
      assert_response :not_modified
    end
  end

  test "an association that groups its records counts them" do
    grouped = Organization.reflect_on_association(:loans).dup
    parent = @organization
    parent.define_singleton_method(:loans) { Loan.where(organization_id: id).group(:id) }

    assert_equal 1, AutoController::Authorizable.visible_children_count(parent, grouped, @user)
  end

  # The comments' own tab, as the generator writes it, drawing a child with no nested pages.
  test "the comment generator's tab lists only the records the user may see" do
    sign_in @user
    with_views("loans/_tab.html.erb" => generated_comments_tab, "comments/_comment.html.erb" => "<p><%= comment.name %></p>") do
      get organization_path(@organization)
    end

    assert_select "#tab-loans h3", "Comments"
    assert_select "#tab-loans p", text: "Mixing desk"
    assert_select "#tab-loans", text: /Mellotron|Harpsichord/, count: 0
  end

  private
    def sign_in(user)
      post session_path, params: { email_address: user.email_address, password: "a-long-enough-password" }
    end

    def tab_count(label)
      css_select("[role=tablist] button").map { it.text.squish }.find { it.start_with?(label) }&.delete_prefix(label)&.strip
    end

    def generated_comments_tab
      File.read(File.expand_path("../../../lib/generators/fusion_comment/templates/views/comments/_tab.html.erb", __dir__))
    end

    # The application's own partials, for the length of the block. Held in memory: a new
    # folder of views makes Rails reload, which drops the connection and this database.
    def with_views(partials)
      paths = OrganizationsController.view_paths
      OrganizationsController.prepend_view_path(ActionView::FixtureResolver.new(partials))
      yield
    ensure
      OrganizationsController.view_paths = paths
    end

    def assert_stale_after
      get organization_path(@organization)
      etag = response.headers["ETag"]
      yield
      get organization_path(@organization), headers: { "If-None-Match" => etag }
      assert_response :ok
    end

    def with_caching
      caching = ActionController::Base.perform_caching
      ActionController::Base.perform_caching = true
      yield
    ensure
      ActionController::Base.perform_caching = caching
    end
end
