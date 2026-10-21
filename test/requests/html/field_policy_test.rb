# frozen_string_literal: true

require "dummy_helper"

# A field policy reaches every auto surface: a member sees "[restricted]" where the
# page, the table, the cards and the JSON would otherwise show the value.
class HtmlFieldPolicyTest < ActionDispatch::IntegrationTest
  setup do
    organization = Organization.create!(name: "Apple Corps")
    @person = Person.create!(first_name: "Ringo", last_name: "Starr", telephone_number: "0151 496 0000", organization: organization)
  end

  test "a member sees the field withheld on the page, the index and the JSON" do
    sign_in sign_up

    get person_path(@person)
    assert_response :ok
    assert_select "p", text: "[restricted]"
    assert_no_match "0151 496 0000", response.body

    get people_path
    assert_no_match "0151 496 0000", response.body

    get person_path(@person, format: :json), headers: bearer(User.last)
    assert_nil response.parsed_body["telephone_number"]
  end

  test "a member sees the field withheld on the edit form" do
    sign_in sign_up

    get edit_person_path(@person)
    assert_response :ok
    assert_no_match "0151 496 0000", response.body
  end

  # The index caches a row per record; a row now differs by viewer, so the cache
  # must not hand one viewer's row to another. The dummy runs on a null store, so
  # this test brings its own.
  test "a cached index row rendered for an admin is not served to a member" do
    with_caching do
      sign_in sign_up("admin@example.com", role: :admin)
      get people_path
      assert_match "0151 496 0000", response.body

      reset!
      sign_in sign_up
      get people_path
      assert_response :ok
      assert_no_match "0151 496 0000", response.body
    end
  end

  # The show page's ETag must differ by viewer, or a member revalidating with an
  # admin's tag gets 304 and the admin's page.
  test "an admin's ETag does not validate a member's request" do
    admin = sign_up("admin@example.com", role: :admin)
    get person_path(@person, format: :json), headers: bearer(admin)
    admin_etag = response.headers["ETag"]
    assert admin_etag.present?

    get person_path(@person, format: :json), headers: bearer(sign_up).merge("If-None-Match" => admin_etag)
    assert_response :ok
    assert_nil response.parsed_body["telephone_number"]
  end

  # A rule on the association withholds the record it points at, and its key.
  test "a member sees neither the manager nor the manager's id, and an admin sees both" do
    boss = Person.create!(first_name: "Brian", last_name: "Epstein", organization: @person.organization)
    @person.update!(manager: boss)

    sign_in sign_up
    get person_path(@person)
    assert_response :ok
    assert_no_match "Brian Epstein", response.body
    get edit_person_path(@person)
    assert_no_match "Brian Epstein", response.body
    assert_select "[name='person[manager_id]']", count: 0

    reset!
    sign_in sign_up("admin@example.com", role: :admin)
    get person_path(@person)
    assert_match "Brian Epstein", response.body
    get edit_person_path(@person)
    assert_select "input[name='person[manager_id]'][value=?]", boss.id.to_s
  end

  # A field the viewer may not read is not theirs to write.
  test "a member cannot write a field they may not read, and an admin can" do
    boss = Person.create!(first_name: "Brian", last_name: "Epstein", organization: @person.organization)

    sign_in sign_up
    patch person_path(@person), params: { person: { first_name: "Richard", telephone_number: "0151 496 0001", manager_id: boss.id } }
    assert_redirected_to person_path(@person)
    @person.reload
    assert_equal "Richard", @person.first_name
    assert_equal "0151 496 0000", @person.telephone_number
    assert_nil @person.manager

    reset!
    sign_in sign_up("admin@example.com", role: :admin)
    patch person_path(@person), params: { person: { telephone_number: "0151 496 0001", manager_id: boss.id } }
    assert_redirected_to person_path(@person)
    @person.reload
    assert_equal "0151 496 0001", @person.telephone_number
    assert_equal boss, @person.manager
  end

  # Search must not match on a field the viewer may not read (#118).
  test "a member cannot find a person by digits of a number they may not read, and an admin can" do
    sign_in sign_up
    get people_path(q: "0151")
    assert_response :ok
    assert_no_match "Ringo Starr", response.body

    reset!
    sign_in sign_up("admin@example.com", role: :admin)
    get people_path(q: "0151")
    assert_match "Ringo Starr", response.body
  end

  # A rule with an owner atom needs the record to answer; search judges on a blank
  # one and fails closed, so even the owner cannot search by that field.
  test "an owner-atom rule keeps a field out of search even for the owner" do
    owner = sign_up
    @person.update!(owner: owner, title: "Drummer")

    sign_in owner
    get person_path(@person)
    assert_match "Drummer", response.body
    get people_path(q: "drummer")
    assert_no_match "Ringo Starr", response.body

    reset!
    sign_in sign_up("admin@example.com", role: :admin)
    get people_path(q: "drummer")
    assert_match "Ringo Starr", response.body
  end

  test "an admin sees the value" do
    sign_in sign_up("admin@example.com", role: :admin)

    get person_path(@person)
    assert_match "0151 496 0000", response.body
  end

  private

  def sign_in(user)
    post session_path, params: { email_address: user.email_address, password: "a-long-enough-password" }
  end

  def with_caching
    store, caching = Rails.cache, ActionController::Base.perform_caching
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    ActionController::Base.cache_store = Rails.cache
    ActionController::Base.perform_caching = true
    yield
  ensure
    Rails.cache = store
    ActionController::Base.cache_store = store
    ActionController::Base.perform_caching = caching
  end
end
