# frozen_string_literal: true

require "dummy_helper"

# FusionPolicy.hidden_records says how a request for a record the user may not see is
# answered: :forbidden, the default, says they may not; :not_found answers as for a
# record that does not exist, so the answer does not say that it does.
class PolicyHiddenRecordsTest < ActionDispatch::IntegrationTest
  setup do
    @user = sign_up
    @other = sign_up("george@example.com")
    sign_in
    @product = Product.create!(name: "Abbey Road", organization: Organization.create!(name: "Apple Corps"), status: :active)
    @note = Note.create!(name: "Mix", owner: @other)
  end

  teardown { FusionPolicy.hidden_records = :forbidden }

  test "by default a hidden record is refused" do
    get note_path(@note)
    assert_response :forbidden
  end

  test "with :not_found every action on a hidden record answers as for no record" do
    FusionPolicy.hidden_records = :not_found

    [ @note.id, 0 ].each do |id|
      get note_path(id)
      assert_response :not_found
      get edit_note_path(id)
      assert_response :not_found
      patch note_path(id), params: { note: { name: "Remix" } }
      assert_response :not_found
      delete note_path(id)
      assert_response :not_found
    end
    assert_equal "Mix", @note.reload.name
  end

  test "the JSON of a hidden record is the JSON of no record" do
    FusionPolicy.hidden_records = :not_found

    assert_equal json_answer(product_path(0, format: :json)), json_answer(product_path(@product, format: :json))
    assert_response :not_found
    assert_equal json_answer(catalogue_item_path(0, format: :jsonapi)), json_answer(catalogue_item_path(@product, format: :jsonapi))
    assert_response :not_found
  end

  test "a page nested under a hidden parent answers as for no parent" do
    FusionPolicy.hidden_records = :not_found

    get product_notes_path(@product)
    assert_response :not_found
  end

  test "a record the user may see and not change is still refused, with the reason" do
    FusionPolicy.hidden_records = :not_found
    own = Note.create!(name: "Demo", owner: @user)

    patch note_path(own), params: { note: { owner_id: @other.id } }
    assert_response :forbidden
    assert_equal @user, own.reload.owner
  end

  test "a value submitted for a hidden record does not show that it exists" do
    FusionPolicy.hidden_records = :not_found

    with_own_controller do
      [ @note.id, 0 ].each do |id|
        patch "/own_notes/#{id}", params: { note: { owner_id: @user.id } }
        assert_response :not_found
        patch "/own_notes/#{id}", params: { note: { name: "Remix" } }
        assert_response :not_found
      end
    end
  end

  test "a submitted value that would hide the record is refused as any other, when the user may see it" do
    FusionPolicy.hidden_records = :not_found
    own = Note.create!(name: "Demo", owner: @user)

    with_own_controller do
      patch "/own_notes/#{own.id}", params: { note: { owner_id: @other.id } }
      assert_response :forbidden
    end
  end

  test "authorize! raises what Rails raises for no record" do
    FusionPolicy.hidden_records = :not_found
    own = Note.create!(name: "Demo", owner: @user)

    with_own_controller do
      get "/own_notes/#{own.id}"
      assert_response :success
      missing = own_controller_error(0)
      assert_equal missing, own_controller_error(@note.id).gsub(@note.id.to_s, "0")
    end
  end

  test "a hidden record behind a decorator answers as for no record" do
    FusionPolicy.hidden_records = :not_found
    decorated = SimpleDelegator.new(@note)

    assert_kind_of ActiveRecord::RecordNotFound, FusionPolicy.refusal(FusionPolicy.check(@user, decorated, :show), @user)
  end

  test "a record of a model without a policy answers as for no record" do
    FusionPolicy.hidden_records = :not_found

    get secret_path(Secret.create!(name: "Master tape"))
    assert_response :not_found
    get secret_path(0)
    assert_response :not_found
  end

  test "an index and a new record are still refused, since they name no record" do
    FusionPolicy.hidden_records = :not_found

    get products_path
    assert_response :forbidden
    get new_product_path
    assert_response :forbidden
  end

  test "an answer it does not know raises" do
    assert_raises(ArgumentError) { FusionPolicy.hidden_records = :gone }
  end

  class LockedNote < ApplicationRecord
    self.table_name = "notes"
    belongs_to :owner, class_name: "User"
    policy visible_to: :owner, editable_by: :admin
  end

  # An application's own controller: it assigns before it asks, and answers a missing
  # record in Rails' words.
  class OwnNotesController < ApplicationController
    include FusionPolicy::Authorizable

    rescue_from(ActiveRecord::RecordNotFound) { |error| render json: [ error.message, error.model, error.primary_key, error.id ], status: :not_found }

    def show
      authorize! Note.find(params[:id])
      render plain: "shown"
    end

    def update
      note = LockedNote.find(params[:id])
      note.assign_attributes(params.expect(note: [ :name, :owner_id ]))
      authorize! note
      render plain: "assigned"
    end
  end

  private
    def sign_in = post(session_path, params: { email_address: @user.email_address, password: "a-long-enough-password" })

    # The other routes start a session of their own.
    def with_own_controller
      with_routing do |routes|
        routes.draw do
          resources :own_notes, only: %i[ show update ], controller: "policy_hidden_records_test/own_notes"
          resource :session, only: %i[ new create destroy ]
          root "sessions#new"
        end
        sign_in
        yield
      end
    end

    def own_controller_error(id)
      get "/own_notes/#{id}"
      assert_response :not_found
      response.body
    end

    def json_answer(path)
      get path, headers: bearer(@user)
      response.body
    end
end
