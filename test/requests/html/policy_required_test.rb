# frozen_string_literal: true

require "dummy_helper"

# Every page asks a policy: a model with none is refused, a form is judged by the
# values it sends, and a child is reached only through a parent the user may see.
class HtmlPolicyRequiredTest < ActionDispatch::IntegrationTest
  setup do
    @user = sign_up
    @other = sign_up("pete@example.com")
    post session_path, params: { email_address: @user.email_address, password: "a-long-enough-password" }
    @secret = Secret.create!(name: "Fifth Beatle")
    @note = Note.create!(owner: @user, name: "Set list")
  end

  test "a model without a policy is refused on every action" do
    [ -> { get secrets_path }, -> { get secret_path(@secret) }, -> { get new_secret_path },
      -> { post secrets_path, params: { secret: { name: "Sixth" } } }, -> { get edit_secret_path(@secret) },
      -> { patch secret_path(@secret), params: { secret: { name: "Sixth" } } }, -> { delete secret_path(@secret) } ].each do |request|
      request.call
      assert_response :forbidden
    end
    assert_equal [ "Fifth Beatle" ], Secret.pluck(:name)
  end

  test "a model without a policy is not found by the global search, and has no sidebar entry" do
    get fusion_global_search_path(q: "Fifth")

    assert_no_match(/Fifth Beatle/, response.body)
    assert_select "a[href=?]", secrets_path, count: 0
  end

  test "a form may not point a record at a class its polymorphic association does not allow" do
    post notes_path, params: { note: { name: "Moved", owner_id: @user.id, notable_type: "User", notable_id: @other.id } }

    assert_response :bad_request
    assert_nil Note.find_by(name: "Moved")
  end

  test "a record is judged by the values submitted, on create and on update" do
    assert_no_difference -> { Note.count } do
      post notes_path, params: { note: { name: "Planted", owner_id: @other.id } }
    end
    assert_response :forbidden

    patch note_path(@note), params: { note: { owner_id: @other.id } }
    assert_response :forbidden
    assert_equal @user, @note.reload.owner
  end

  test "a form has no field for a model the user may not view at all" do
    Product.create!(organization: Organization.create!(name: "Apple Corps"), name: "White Album")

    get new_note_path(note: { owner_id: @user.id })
    assert_response :ok
    assert_select "[name='note[product_id]']", count: 0
    assert_no_match "White Album", response.body
  end

  test "a child is reached only through a parent the user may see" do
    product = Product.create!(organization: Organization.create!(name: "Apple Corps"), name: "White Album", status: :active)

    get product_notes_path(product)
    assert_response :forbidden
  end
end
