# frozen_string_literal: true

require "dummy_helper"

# A belongs_to named in typeahead_belongs_to:, and every polymorphic one, is picked
# with a typeahead. A parent the viewer may not see is withheld everywhere. A nested
# form has no field for its own parent.
class HtmlTypeaheadFieldTest < ActionDispatch::IntegrationTest
  setup do
    @admin = sign_up("admin@example.com", role: :admin)
    sign_in @admin
    @organization = Organization.create!(name: "Apple Corps")
    @boss = Manager.create!(first_name: "Brian", last_name: "Epstein", organization: @organization)
    @person = Person.create!(first_name: "Ringo", last_name: "Starr", organization: @organization, manager: @boss)
  end

  test "a named belongs_to is a typeahead holding the current record, and the others stay selects" do
    get edit_person_path(@person)

    assert_response :ok
    assert_select "[data-controller=typeahead][data-typeahead-url-value=?]", fusion_typeahead_path(type: "Person") do
      assert_select "input[type=hidden][name='person[manager_id]'][value=?]", @boss.id.to_s
      assert_select "input[role=combobox][value='Brian Epstein']"
    end
    assert_select "select[name='person[organization_id]'] option[selected]", text: "Apple Corps"
  end

  test "a select offers the records the viewer may see in display order" do
    Organization.create!(name: "Abbey Road Studios")

    get new_person_path
    offered = css_select("select[name='person[organization_id]'] option").reject { |option| option["value"].blank? }.map(&:text)
    assert_equal [ "Abbey Road Studios", "Apple Corps" ], offered
  end

  test "a polymorphic belongs_to is a typeahead over the classes declaring the association, with no New button" do
    get new_note_path(note: { owner_id: @admin.id })

    assert_response :ok
    assert_select "[data-controller=typeahead][data-typeahead-url-value=?]", fusion_typeahead_path(polymorphic_type: "Notable") do
      assert_select "input[type=hidden][name='note[notable_id]']"
      assert_select "input[type=hidden][name='note[notable_type]']"
    end
    assert_select "button[aria-label='New notable']", count: 0
    assert_select "button[aria-label='New product']", 1
  end

  test "a viewer whose policy grants no view of the model gets no field" do
    member = sign_up
    reset!
    sign_in member

    get new_note_path(note: { owner_id: member.id })
    assert_response :ok
    assert_select "[name='note[product_id]']", count: 0
    assert_select "label", text: "Product", count: 0
  end

  test "a parent the viewer may not see is withheld on the page, the table, the JSON and the form" do
    product = Product.create!(organization: @organization, name: "White Album")
    member = sign_up
    note = Note.create!(owner: member, product: product, name: "Set list")
    reset!
    sign_in member

    get note_path(note)
    assert_response :ok
    assert_select "p", text: "[restricted]"
    assert_no_match "White Album", response.body

    get notes_path
    assert_select "td", text: "[restricted]"
    assert_no_match "White Album", response.body

    assert_nil Auto::Representation.new(note, controller: nil, viewer: member).references.find { |reflection, _| reflection.name == :product }.last

    get edit_note_path(note)
    assert_select "[name='note[product_id]']", count: 0
    assert_match "Belongs to a product you may not see", response.body
    assert_no_match "White Album", response.body

    patch note_path(note), params: { note: { name: "Set list, revised" } }
    assert_equal product, note.reload.product
  end

  test "an inline create answers the record's id, type and name, as the lists name it" do
    post people_path(inline: 1), params: { person: { first_name: "George", last_name: "Harrison", organization_id: @organization.id } },
      headers: { "Turbo-Frame" => "inline_new_manager" }

    assert_response :ok
    assert_select "turbo-frame#inline_new_manager [data-created-id=?][data-created-type=Person][data-created-display='George Harrison']", Person.last.id.to_s
  end

  test "a polymorphic type outside the classes the association allows is 400, and one inside is saved" do
    post notes_path, params: { note: { name: "Moved", owner_id: @admin.id, notable_type: "User", notable_id: @admin.id } }
    assert_response :bad_request
    assert_nil Note.find_by(name: "Moved")

    post notes_path, params: { note: { name: "Pinned", owner_id: @admin.id, notable_type: "Person", notable_id: @boss.id } }
    assert_response :redirect
    assert_equal @boss, Note.find_by!(name: "Pinned").notable
  end

  test "a record's JSON carries a polymorphic reference with its type" do
    note = Note.create!(owner: @admin, name: "Pinned", notable: @boss)

    representation = Auto::Representation.new(note, controller: nil, viewer: @admin)
    reflection, associated = representation.references.find { |reflection, _| reflection.name == :notable }
    assert reflection.polymorphic?
    assert_equal @boss, associated
  end

  test "a nested form has no field for its parent, its table no column, and a sent key is ignored" do
    product = Product.create!(organization: @organization, name: "Abbey Road", status: :active)
    other = Product.create!(organization: @organization, name: "Revolver", status: :active)

    assert_not_includes Products::NotesController.permitted_attributes, :product_id

    get new_product_note_path(product, note: { owner_id: @admin.id })
    assert_response :ok
    assert_select "[name='note[product_id]']", count: 0

    Note.create!(owner: @admin, product: product, name: "Take 1")
    get product_notes_path(product)
    assert_response :ok
    assert_select "th", text: "Product", count: 0

    post product_notes_path(product), params: { note: { name: "Take 2", owner_id: @admin.id, product_id: other.id } }
    assert_equal product, Note.find_by!(name: "Take 2").product
  end

  test "a nested edit form has no field for its parent either, and a sent key cannot move the record" do
    product = Product.create!(organization: @organization, name: "Abbey Road", status: :active)
    other = Product.create!(organization: @organization, name: "Revolver", status: :active)
    note = Note.create!(owner: @admin, product: product, name: "Take 1")

    get edit_product_note_path(product, note)
    assert_response :ok
    assert_select "[name='note[product_id]']", count: 0

    patch product_note_path(product, note), params: { note: { name: "Take 1, revised", product_id: other.id } }
    note.reload
    assert_equal product, note.product
    assert_equal "Take 1, revised", note.name
  end

  test "the JSON reads a withheld parent's key as it reads a withheld field" do
    product = Product.create!(organization: @organization, name: "White Album")
    member = sign_up
    note = Note.create!(owner: member, product: product, name: "Set list")

    assert_instance_of FusionPolicy::ForbiddenField, Auto::Representation.new(note, controller: nil, viewer: member).attributes[:product_id]
    assert_equal product.id, Auto::Representation.new(note, controller: nil, viewer: @admin).attributes[:product_id]
  end

  # A row's cache key carries the viewer whenever the row can differ by viewer: a
  # parent one viewer may not see is [restricted] for them alone.
  test "a row that names a parent is cached per viewer" do
    Current.set(user: @admin) do
      assert_equal @admin, ApplicationController.helpers.cache_viewer_for(Payment)
      assert_nil ApplicationController.helpers.cache_viewer_for(Tag)
    end
  end

  private

  def sign_in(user)
    post session_path, params: { email_address: user.email_address, password: "a-long-enough-password" }
  end
end
