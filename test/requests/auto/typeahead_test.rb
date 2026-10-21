# frozen_string_literal: true

require "dummy_helper"

# The one answer behind every typeahead: the records the viewer may see, of one
# class or of every class a polymorphic association can point at, matching what
# they typed.
class AutoTypeaheadTest < ActionDispatch::IntegrationTest
  setup do
    @admin = sign_up("admin@example.com", role: :admin)
    sign_in @admin
    @apple = Organization.create!(name: "Apple Corps")
    @abbey = Organization.create!(name: "Abbey Road Studios")
    @ringo = @apple.people.create!(first_name: "Ringo", last_name: "Starr")
    @brian = Manager.create!(first_name: "Brian", last_name: "Epstein", organization: @apple)
  end

  test "one class answers its records in display order, as one group named for the class" do
    get fusion_typeahead_path(type: "Organization"), as: :json

    assert_response :ok
    assert_equal 1, groups.size
    assert_equal "Organization", groups.first["type"]
    assert_equal "Organizations", groups.first["label"]
    assert_equal false, groups.first["more"]
    assert_equal [ "Abbey Road Studios", "Apple Corps" ], names
    assert_equal @abbey.id, groups.first["records"].first["id"]
  end

  test "q narrows term by term, through the columns the model's index reads through" do
    get fusion_typeahead_path(type: "Organization", q: "road studios"), as: :json
    assert_equal [ "Abbey Road Studios" ], names

    get fusion_typeahead_path(type: "Person", q: "apple"), as: :json
    assert_equal [ "Ringo Starr", "Brian Epstein" ], names, "found through the organization the index includes, in id order since name is a method"
  end

  test "an STI subtype answers only its own rows, typed as its base class" do
    get fusion_typeahead_path(type: "Manager"), as: :json

    assert_equal [ "Brian Epstein" ], names
    assert_equal "Person", groups.first["type"]
  end

  test "a polymorphic type answers every class declaring the association, grouped, with a subclass under its base" do
    get fusion_typeahead_path(polymorphic_type: "Notable"), as: :json

    assert_equal [ "Organizations", "People" ], groups.map { |group| group["label"] }
    assert_equal [ "Organization", "Person" ], groups.map { |group| group["type"] }
    assert_equal [ "Ringo Starr", "Brian Epstein" ], groups.last["records"].map { |record| record["name"] }
  end

  test "a polymorphic type leaves out a class with nothing matching, and a single class answers empty" do
    get fusion_typeahead_path(polymorphic_type: "Notable", q: "abbey"), as: :json
    assert_equal [ "Organizations" ], groups.map { |group| group["label"] }

    get fusion_typeahead_path(type: "Organization", q: "nothing like it"), as: :json
    assert_equal 1, groups.size
    assert_equal [], names
  end

  test "a model with no policy, and a model the viewer may not see, answer nothing" do
    Product.create!(organization: @apple, name: "White Album")
    Secret.create!(name: "Fifth Beatle")

    get fusion_typeahead_path(type: "Secret"), as: :json
    assert_equal [], names

    reset!
    sign_in sign_up
    get fusion_typeahead_path(type: "Product"), as: :json
    assert_equal [], names
  end

  test "a record without a name is named by its model and id" do
    payment = Payment.create!(organization: @apple, amount: 48)

    get fusion_typeahead_path(type: "Payment"), as: :json
    assert_equal [ "Payment #{payment.id}" ], names
  end

  test "a page is 20 rows, and says when more match" do
    25.times { |i| Organization.create!(name: "Org #{i.to_s.rjust(2, "0")}") }

    get fusion_typeahead_path(type: "Organization"), as: :json
    assert_equal 20, groups.first["records"].size
    assert groups.first["more"]

    # Every term must match: "1" is in 01, 10 to 19 and 21.
    get fusion_typeahead_path(type: "Organization", q: "org 1"), as: :json
    assert_equal 12, groups.first["records"].size
    assert_not groups.first["more"]
  end

  test "q is trimmed and cut at 100 characters" do
    Organization.create!(name: "a" * 100)

    get fusion_typeahead_path(type: "Organization", q: " #{"a" * 100}zzz "), as: :json
    assert_equal [ "a" * 100 ], names
  end

  test "a name that is no model is 404, and both parameters at once are 400" do
    get fusion_typeahead_path(type: "Nothing"), as: :json
    assert_response :not_found

    get fusion_typeahead_path(type: "Organization", polymorphic_type: "Notable"), as: :json
    assert_response :bad_request
  end

  test "without a session the answer is 401" do
    reset!

    get fusion_typeahead_path(type: "Organization"), as: :json
    assert_response :unauthorized
  end

  private

  def sign_in(user)
    post session_path, params: { email_address: user.email_address, password: "a-long-enough-password" }
  end

  def groups
    response.parsed_body["groups"]
  end

  def names
    groups.flat_map { |group| group["records"].map { |record| record["name"] } }
  end
end
