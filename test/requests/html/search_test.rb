# frozen_string_literal: true

require "dummy_helper"

# The index search: every term must match some column, case does not matter, a
# column of an included association counts, and the nested index searches its own.
class HtmlSearchTest < ActionDispatch::IntegrationTest
  setup do
    @apple = Organization.create!(name: "Apple Corps")
    @northern = Organization.create!(name: "Northern Songs")
    @ringo = @apple.people.create!(first_name: "Ringo", last_name: "Starr")
    @john = @apple.people.create!(first_name: "John", last_name: "Lennon")
    @paul = @northern.people.create!(first_name: "Paul", last_name: "McCartney")

    user = sign_up
    post session_path, params: { email_address: user.email_address, password: "a-long-enough-password" }
  end

  test "every term must match" do
    get people_path(q: "ringo starr")
    assert_response :ok
    assert_match "Ringo Starr", response.body
    assert_no_match "John Lennon", response.body

    get people_path(q: "ringo lennon")
    assert_no_match "Ringo Starr", response.body
    assert_no_match "John Lennon", response.body
  end

  test "case does not matter" do
    get people_path(q: "RINGO")
    assert_match "Ringo Starr", response.body
  end

  test "a column of an included association counts" do
    get people_path(q: "apple")
    assert_match "Ringo Starr", response.body
    assert_match "John Lennon", response.body
    assert_no_match "Paul McCartney", response.body
  end

  test "the nested index searches its own collection" do
    get organization_people_path(@apple, q: "john")
    assert_response :ok
    assert_match "John Lennon", response.body
    assert_no_match "Ringo Starr", response.body

    get organization_people_path(@apple, q: "paul")
    assert_no_match "Paul McCartney", response.body
  end

  test "the search box keeps the query and an empty result says so" do
    get people_path(q: "zzz")
    assert_response :ok
    assert_select "input[name=q][value=zzz]"
    assert_no_match "Ringo Starr", response.body
    assert_match "No people yet.", response.body
  end
end
