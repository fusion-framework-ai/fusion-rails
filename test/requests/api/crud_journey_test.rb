# frozen_string_literal: true

require "dummy_helper"

class ApiCrudJourneyTest < ActionDispatch::IntegrationTest
  setup do
    @organization = Organization.create!(name: "Apple Corps")
    @headers = bearer(sign_up, permission: :write)
  end

  test "a write token creates, reads, updates and destroys a person" do
    post people_path, params: { first_name: "Ringo", last_name: "Starr", organization_id: @organization.id }, headers: @headers, as: :json
    assert_response :created
    person = Person.last
    assert_equal person_url(person), response.headers["Location"]
    assert_equal "Person", response.parsed_body["type"]
    assert_equal @organization.id, response.parsed_body["organization_id"]
    assert_equal({ "id" => @organization.id, "name" => "Apple Corps", "url" => organization_url(@organization) }, response.parsed_body["organization"])
    assert_equal person_url(person), response.parsed_body["url"]
    assert_match(/Z\z/, response.parsed_body["created_at"])

    get person_path(person), headers: @headers, as: :json
    assert_response :ok
    assert_equal "Ringo Starr", response.parsed_body["name"]
    assert response.headers["ETag"].present?

    patch person_path(person), params: { person: { first_name: "Richard" } }, headers: @headers, as: :json
    assert_response :ok
    assert_equal "Richard Starr", response.parsed_body["name"]

    patch person_path(person), params: { organization_id: nil }, headers: @headers, as: :json
    assert_response :unprocessable_entity
    assert_equal [ "must exist" ], response.parsed_body["organization"]

    delete person_path(person), headers: @headers, as: :json
    assert_response :no_content
    assert_not Person.exists?(person.id)
  end

  test "a flat body writes a money column and a keyed one does the same" do
    admin = bearer(sign_up("admin@example.com", role: :admin), permission: :write)

    post products_path, params: { name: "Drum kit", sku: "DK-1", price: "12.50", organization_id: @organization.id }, headers: admin, as: :json
    assert_response :created
    assert_equal Money.new("12.50", "USD"), Product.last.price

    post products_path, params: { product: { name: "Cymbal", sku: "CY-1", price: "8", organization_id: @organization.id } }, headers: admin, as: :json
    assert_response :created
    assert_equal Money.new("8", "USD"), Product.last.price
  end

  test "a money column given text that is not an amount answers 422 with the error" do
    admin = bearer(sign_up("admin@example.com", role: :admin), permission: :write)

    assert_no_difference -> { Product.count } do
      post products_path, params: { name: "Drum kit", sku: "DK-1", price: "abc", organization_id: @organization.id }, headers: admin, as: :json
    end
    assert_response :unprocessable_entity
    assert_equal [ "is not an amount" ], response.parsed_body["price"]
  end

  test "the index pages with a Link header that carries the query and nothing else" do
    25.times { |i| @organization.people.create!(first_name: "Person", last_name: i.to_s) }

    get people_path, headers: @headers, as: :json
    assert_response :ok
    assert_equal 20, response.parsed_body.size
    assert_equal %(<#{people_url(page: 2, format: :json)}>; rel="next"), response.headers["Link"]

    get people_path(page: 2), headers: @headers, as: :json
    assert_equal 5, response.parsed_body.size
    assert_nil response.headers["Link"]

    # Query keys that url_for would read as options are not read as options.
    get people_path(q: "person", host: "evil.example", protocol: "ftp", controller: "nope"), headers: @headers, as: :json
    assert_response :ok
    link = response.headers["Link"]
    assert_match %r{\A<http://www\.example\.com/people\.json\?}, link
    assert_includes link, "q=person"
    assert_not_includes link, "evil"
  end

  test "the index loads a page's parents once, not once per row" do
    5.times { |i| Organization.create!(name: "Org #{i}").people.create!(first_name: "Person", last_name: i.to_s) }

    queries = []
    subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") { |event| queries << event.payload[:sql] }
    get people_path, headers: @headers, as: :json
    ActiveSupport::Notifications.unsubscribe(subscriber)

    assert_response :ok
    assert_equal 5, response.parsed_body.map { |person| person.dig("organization", "name") }.uniq.size
    assert_equal 1, queries.count { |sql| sql.start_with?('SELECT "organizations"') }, queries.join("\n")
  end

  test "search and an enum filter narrow the index" do
    @organization.people.create!(first_name: "Ringo", last_name: "Starr")
    @organization.people.create!(first_name: "George", last_name: "Harrison")

    get people_path(q: "ringo"), headers: @headers, as: :json
    assert_equal [ "Ringo Starr" ], response.parsed_body.map { |person| person["name"] }

    admin = bearer(sign_up("admin@example.com", role: :admin))
    @organization.products.create!(name: "Drum kit", status: :active)
    @organization.products.create!(name: "Old kit", status: :archived)

    get products_path(status: "active"), headers: admin, as: :json
    assert_equal [ "Drum kit" ], response.parsed_body.map { |product| product["label"][/\A[^(]+/].strip }
  end

  test "a show answers 304 until the record or a record it names changes" do
    person = @organization.people.create!(first_name: "Ringo", last_name: "Starr")

    get person_path(person), headers: @headers, as: :json
    etag = response.headers["ETag"]

    get person_path(person), headers: @headers.merge("If-None-Match" => etag), as: :json
    assert_response :not_modified

    @organization.update!(name: "Apple Corps Ltd")
    get person_path(person), headers: @headers.merge("If-None-Match" => etag), as: :json
    assert_response :ok
    assert_equal "Apple Corps Ltd", response.parsed_body.dig("organization", "name")
  end

  test "a nested index answers under its parent, and its permit decides what a body may set" do
    @organization.people.create!(first_name: "Ringo", last_name: "Starr")
    other = Organization.create!(name: "Other")
    other.people.create!(first_name: "Someone", last_name: "Else")

    get organization_people_path(@organization), headers: @headers, as: :json
    assert_response :ok
    assert_equal [ "Ringo Starr" ], response.parsed_body.map { |person| person["name"] }
    assert_equal organization_person_url(@organization, Person.first), response.parsed_body.first["url"]
    assert_equal @organization.id, response.parsed_body.first["organization_id"], "shown, because key_attributes names it"

    post organization_people_path(@organization), params: { first_name: "George", last_name: "Harrison", organization_id: other.id }, headers: @headers, as: :json
    assert_response :created
    assert_equal @organization, Person.last.organization, "organization_id is not in the nested permit, so the parent decides"
  end

  test "a record links the collections a nested controller draws, and only those" do
    get organization_path(@organization), headers: @headers, as: :json
    assert_response :ok
    assert_equal organization_people_url(@organization), response.parsed_body["people_url"]
    assert_not response.parsed_body.key?("products_url"), "products are not nested under an organization"
  end

  test "a subclass is served, and linked, by its base's controller" do
    manager = Manager.create!(first_name: "Brian", last_name: "Epstein", organization: @organization)

    get person_path(manager), headers: @headers, as: :json
    assert_response :ok
    assert_equal "Manager", response.parsed_body["type"]
    assert_equal person_url(manager), response.parsed_body["url"]

    get people_path, headers: @headers, as: :json
    assert_equal [ person_url(manager) ], response.parsed_body.map { |person| person["url"] }
  end

  test "an app's own partial replaces the derived shape, on a read and on a write" do
    admin = bearer(sign_up("admin@example.com", role: :admin), permission: :write)
    product = @organization.products.create!(name: "Drum kit", sku: "DK-1", category: :goods, price: Money.new("12.50", "USD"))

    get product_path(product), headers: admin, as: :json
    assert_response :ok
    assert_equal({ "id" => product.id, "label" => "Drum kit (DK-1)", "price" => { "amount" => "12.5", "currency" => "USD" } }, response.parsed_body)

    patch product_path(product), params: { sku: "DK-2" }, headers: admin, as: :json
    assert_response :ok
    assert_equal "Drum kit (DK-2)", response.parsed_body["label"]
  end
end
