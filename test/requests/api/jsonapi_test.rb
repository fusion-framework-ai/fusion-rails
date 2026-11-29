# frozen_string_literal: true

require "dummy_helper"

# api: :jsonapi, against the JSON:API 1.1 specification (https://jsonapi.org/format/):
# the document a record is, the query parameters it takes, the writes, and the
# answer to each request the specification says a server refuses.
class ApiJsonApiTest < ActionDispatch::IntegrationTest
  MEDIA_TYPE = "application/vnd.api+json"

  setup do
    @organization = Organization.create!(name: "Apple Corps")
    @ringo = Person.create!(first_name: "Ringo", last_name: "Starr", email_address: "ringo@example.com",
      telephone_number: "555-0100", organization: @organization)
    @member = sign_up
    @admin = sign_up("george@example.com", role: :admin)
  end

  test "a record is a resource object, with its belongs_to as a relationship" do
    get contact_path(@ringo), headers: reader(@member)

    assert_response :ok
    assert_equal MEDIA_TYPE, response.media_type
    assert_includes response.headers["Vary"], "Accept"
    data = document["data"]
    assert_equal "people", data["type"]
    assert_equal @ringo.id.to_s, data["id"]
    assert_equal "Ringo Starr", data.dig("attributes", "name")
    assert_not data["attributes"].key?("organization_id"), "a foreign key is a relationship, not an attribute"
    assert_equal({ "type" => "organizations", "id" => @organization.id.to_s }, data.dig("relationships", "organization", "data"))
    assert_equal organization_url(@organization), data.dig("relationships", "organization", "links", "related")
    assert_equal contact_url(@ringo), data.dig("links", "self")
    assert_equal({ "version" => "1.1" }, document["jsonapi"])
  end

  test "a field level policy check withholds an attribute as null" do
    get contact_path(@ringo), headers: reader(@member)
    assert_nil document.dig("data", "attributes", "telephone_number")

    get contact_path(@ringo), headers: reader(@admin)
    assert_equal "555-0100", document.dig("data", "attributes", "telephone_number")
  end

  test "include puts each related record in included, once" do
    Person.create!(first_name: "Paul", last_name: "McCartney", organization: @organization)

    get contacts_path(include: "organization"), headers: reader(@member)

    assert_response :ok
    assert_equal [ [ "organizations", @organization.id.to_s ] ], document["included"].map { [ it["type"], it["id"] ] }
    assert_equal "Apple Corps", document["included"].first.dig("attributes", "name")
  end

  test "include of anything but a belongs_to the record shows is answered 400" do
    get contacts_path(include: "notes"), headers: reader(@member)

    assert_response :bad_request
    assert_equal "400", document["errors"].first["status"]
    assert_equal({ "parameter" => "include" }, document["errors"].first["source"])
  end

  test "fields returns only the fields named" do
    get contact_path(@ringo, fields: { people: "name" }), headers: reader(@member)

    assert_equal [ "name" ], document.dig("data", "attributes").keys
    assert_nil document.dig("data", "relationships")
  end

  test "filter searches, and filters by an enum" do
    Person.create!(first_name: "Paul", last_name: "McCartney", organization: @organization)
    get contacts_path(filter: { q: "ringo" }), headers: reader(@member)
    assert_equal [ @ringo.id.to_s ], document["data"].map { it["id"] }

    Product.create!(name: "Abbey Road", sku: "AR-1", status: :active, organization: @organization)
    Product.create!(name: "Help!", sku: "HP-1", status: :draft, organization: @organization)
    get catalogue_items_path(filter: { status: "active" }), headers: reader(@admin)
    assert_equal [ "Abbey Road" ], document["data"].map { it.dig("attributes", "name") }
  end

  test "filter filters by the status of a lifecycle" do
    Invoice.create!(number: "INV-1")
    Invoice.create!(number: "INV-2").create_issuance!

    get invoices_path(filter: { status: "issued" }), headers: reader(@member)

    assert_response :ok
    assert_equal [ "INV-2" ], document["data"].map { it.dig("attributes", "number") }
  end

  test "a page holds 20 records, and the links walk the pages" do
    21.times { |number| Person.create!(first_name: "Person #{number}", last_name: "X", organization: @organization) }

    get contacts_path, headers: reader(@member)
    assert_equal 20, document["data"].size
    assert_nil document.dig("links", "prev")
    next_url = document.dig("links", "next")
    assert_match(/page%5Bnumber%5D=2/, next_url)

    get next_url, headers: reader(@member)
    assert_equal 2, document["data"].size
    assert_match(/page%5Bnumber%5D=1/, document.dig("links", "prev"))
    assert_nil document.dig("links", "next")
  end

  test "sort, an unknown filter, fields without a type, and any other parameter are answered 400" do
    get contacts_path(sort: "name"), headers: reader(@member)
    assert_response :bad_request
    assert_equal({ "parameter" => "sort" }, document["errors"].first["source"])

    get contacts_path(filter: { color: "red" }), headers: reader(@member)
    assert_response :bad_request

    get contacts_path(q: "ringo"), headers: reader(@member)
    assert_response :bad_request

    get contacts_path(fields: "name"), headers: reader(@member)
    assert_response :bad_request
  end

  test "a create takes the document's attributes and relationships" do
    post contacts_path, params: { data: { type: "people", attributes: { first_name: "John", last_name: "Lennon" },
      relationships: { organization: { data: { type: "organizations", id: @organization.id } } } } }.to_json,
      headers: writer(@member)

    assert_response :created
    john = Person.find_by!(first_name: "John")
    assert_equal @organization, john.organization
    assert_equal contact_url(john), response.headers["Location"]
    assert_equal john.id.to_s, document.dig("data", "id")
  end

  test "a create with the wrong type is answered 409, and with a client-generated id 403" do
    post contacts_path, params: { data: { type: "organizations", attributes: { name: "EMI" } } }.to_json, headers: writer(@member)
    assert_response :conflict
    assert_equal({ "pointer" => "/data/type" }, document["errors"].first["source"])

    post contacts_path, params: { data: { type: "people", id: "abc", attributes: { first_name: "John" } } }.to_json, headers: writer(@member)
    assert_response :forbidden
  end

  test "an update changes only what it sends, and an id that is not the URL's is answered 409" do
    patch contact_path(@ringo), params: { data: { type: "people", id: @ringo.id, attributes: { first_name: "Richard" } } }.to_json,
      headers: writer(@member)
    assert_response :ok
    assert_equal [ "Richard", "Starr" ], @ringo.reload.values_at(:first_name, :last_name)

    patch contact_path(@ringo), params: { data: { type: "people", id: "another", attributes: { first_name: "R" } } }.to_json,
      headers: writer(@member)
    assert_response :conflict
  end

  test "a record that does not save is answered 422 with error objects pointing at each field" do
    patch contact_path(@ringo), params: { data: { type: "people", id: @ringo.id,
      relationships: { organization: { data: nil } } } }.to_json, headers: writer(@member)

    assert_response :unprocessable_entity
    error = document["errors"].sole
    assert_equal "422", error["status"]
    assert_equal({ "pointer" => "/data/relationships/organization" }, error["source"])
  end

  test "a destroy is answered 204" do
    delete contact_path(@ringo), headers: writer(@member)

    assert_response :no_content
    assert_not Person.exists?(@ringo.id)
  end

  test "a missing record and a policy refusal are error objects" do
    get contact_path("missing"), headers: reader(@member)
    assert_response :not_found
    assert_equal "404", document["errors"].first["status"]

    product = Product.create!(name: "Abbey Road", sku: "AR-1", organization: @organization)
    get catalogue_item_path(product), headers: reader(@member)
    assert_response :forbidden
    assert_equal MEDIA_TYPE, response.media_type
    assert_equal "403", document["errors"].first["status"]
  end

  test "a collection with a nested controller is a relationship with a related link, and money an object" do
    product = Product.create!(name: "Abbey Road", sku: "AR-1", price: "USD 12.5", organization: @organization)

    get catalogue_item_path(product), headers: reader(@admin)

    assert_equal product_notes_url(product), document.dig("data", "relationships", "notes", "links", "related")
    assert_equal({ "amount" => "12.5", "currency" => "USD" }, document.dig("data", "attributes", "price"))
  end

  test "media type parameters are refused: 415 on the body, 406 in Accept" do
    post contacts_path, params: { data: { type: "people", attributes: { first_name: "John" } } }.to_json,
      headers: writer(@member).merge("Content-Type" => "#{MEDIA_TYPE}; ext=\"https://example.com/ext\"")
    assert_response :unsupported_media_type

    post contacts_path, params: { data: { type: "people", attributes: { first_name: "John" } } }.to_json,
      headers: writer(@member).merge("Content-Type" => "application/json")
    assert_response :unsupported_media_type

    get contact_path(@ringo), headers: reader(@member).merge("Accept" => "#{MEDIA_TYPE}; charset=utf-8")
    assert_response :not_acceptable
  end

  test "each controller answers only the style it declares" do
    get contact_path(@ringo), headers: bearer(@member), as: :json
    assert_response :not_acceptable

    get person_path(@ringo), headers: reader(@member)
    assert_response :not_acceptable
  end

  private
    def reader(user) = bearer(user).merge("Accept" => MEDIA_TYPE)
    def writer(user) = bearer(user, permission: :write).merge("Accept" => MEDIA_TYPE, "Content-Type" => MEDIA_TYPE)
    def document = JSON.parse(response.body)
end
