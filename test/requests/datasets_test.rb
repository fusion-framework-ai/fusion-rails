# frozen_string_literal: true

require "dummy_helper"

# A companion service reads the datasets of test/dummy/app/datasets as the user whose
# session its token belongs to.
class DatasetsTest < ActionDispatch::IntegrationTest
  setup do
    @user = sign_up
    @apple = Organization.create!(name: "Apple Corps")
  end

  test "a dataset is one record on each line, then their number" do
    ringo = @apple.people.create!(first_name: "Ringo", last_name: "Starr", owner: @user, title: "Drummer")
    george = @apple.people.create!(first_name: "George", last_name: "Harrison", manager: ringo, title: "Guitarist")

    read "people"
    assert_response :ok
    assert_equal "application/x-ndjson", response.media_type
    assert_equal "no-store", response.headers["Cache-Control"]
    assert_equal [
      { "id" => ringo.id, "name" => "Ringo Starr", "title" => "Drummer", "organization_id" => @apple.id, "manager_id" => nil, "created_at" => ringo.created_at.as_json },
      { "id" => george.id, "name" => "George Harrison", "title" => nil, "organization_id" => @apple.id, "manager_id" => nil, "created_at" => george.created_at.as_json },
      { "records_count" => 2 }
    ], lines, "George's title is not this user's to see, nor is anyone's manager"

    read "people", as: sign_up("admin@example.com", role: :admin)
    assert_equal [ "Guitarist", ringo.id ], lines.second.values_at("title", "manager_id")
  end

  test "a reader gets the records their policy lets them see" do
    @user.then { Note.create!(name: "Mine", owner: it) }
    Note.create!(name: "Theirs", owner: sign_up("other@example.com"))

    read "notes"
    assert_equal [ "Mine", nil ], lines.map { it["name"] }
    assert_equal({ "records_count" => 1 }, lines.last)
  end

  test "the key of a record the reader may not see is withheld" do
    drums = @apple.products.create!(name: "Drums", status: :active)
    Note.create!(name: "Mine", owner: @user, product: drums)

    read "notes"
    assert_nil lines.first["product_id"]
    admin = sign_up("admin@example.com", role: :admin)
    Note.create!(name: "The admin's", owner: admin, product: drums)
    read "notes", as: admin
    assert_equal drums.id, lines.first["product_id"]
  end

  test "a dataset leaves out what its scope does, and gives an amount with its currency" do
    @apple.products.create!(name: "Drums", price: Money.new(1300, "GBP"), status: :active)
    @apple.products.create!(name: "Sitar", status: :archived)

    read "products", as: sign_up("admin@example.com", role: :admin)
    assert_equal [ "Drums", nil ], lines.map { it["name"] }
    assert_equal({ "amount" => "1300.0", "currency" => "GBP" }, lines.first["price"])
  end

  test "a reader whose role sees none of the model is refused, not sent an empty answer" do
    read "products"
    assert_response :forbidden
    assert_empty response.body
    assert_equal 0, DatasetRead.count
  end

  test "a dataset with no records is its count" do
    read "people"
    assert_equal [ { "records_count" => 0 } ], lines
  end

  test "a dataset that does not exist is 404" do
    [ "secrets", "application", "people_dataset" ].each do |name|
      read name
      assert_response :not_found
    end
  end

  test "only a companion service's token reads a dataset" do
    get dataset_path("people", format: :ndjson)
    assert_response :unauthorized
    get dataset_path("people", format: :ndjson), headers: bearer(@user, permission: :write)
    assert_response :unauthorized
    post session_path, params: { email_address: @user.email_address, password: "a-long-enough-password" }
    get dataset_path("people", format: :ndjson)
    assert_response :unauthorized, "the session cookie is not read"
  end

  test "a reader who signed out reads no more" do
    headers = token_for(@user)
    @user.sessions.destroy_all

    get dataset_path("people", format: :ndjson), headers: headers
    assert_response :unauthorized
  end

  test "a read is on record, and an admin sees it" do
    @apple.people.create!(first_name: "Ringo", last_name: "Starr")
    read "people", report: "headcount"

    dataset_read = DatasetRead.sole
    assert_equal [ "people", @user, "reports", "headcount", 1 ],
      [ dataset_read.dataset_name, dataset_read.user, dataset_read.companion_service_name, dataset_read.report, dataset_read.records_count ]

    get dataset_reads_path, headers: { "Accept" => "text/html" }
    assert_redirected_to new_session_path
    post session_path, params: { email_address: @user.email_address, password: "a-long-enough-password" }
    get dataset_reads_path
    assert_response :forbidden
    admin = sign_up("admin@example.com", role: :admin)
    post session_path, params: { email_address: admin.email_address, password: "a-long-enough-password" }
    get dataset_reads_path
    assert_response :ok
    assert_select "td", text: "headcount"
  end

  test "a read that fails part way is reported, sends no count, keeps its record, and lets the next one in" do
    @apple.people.create!(first_name: "Ringo", last_name: "Starr")
    columns = PeopleDataset.column_names
    PeopleDataset.columns :id, :itself

    error = nil
    assert_error_reported(TypeError) { error = assert_raises(TypeError) { read "people" } }
    assert_match "PeopleDataset has the column itself, which holds a Person", error.message
    assert_nil DatasetRead.sole.records_count

    PeopleDataset.columns(*columns)
    read "people"
    assert_response :ok
  ensure
    PeopleDataset.columns(*columns)
  end

  test "a second read waits its turn, and a client that leaves early gives its turn back" do
    @apple.people.create!(first_name: "Ringo", last_name: "Starr")
    env = Rack::MockRequest.env_for(dataset_path("people", format: :ndjson), "HTTP_AUTHORIZATION" => token_for(@user)["Authorization"])
    status, _headers, body = Rails.application.call(env)
    assert_equal 200, status

    read "people"
    assert_response :service_unavailable
    assert_equal "1", response.headers["Retry-After"]

    assert_no_error_reported { assert_raises(IOError) { body.each { raise IOError, "the client left" } } }
    read "people"
    assert_response :ok
  end

  test "a request that fails before it answers gives its turn back" do
    failing = FusionRails::Dataset::OneAtATime.new(->(_env) { raise "the database is down" })
    assert_raises(RuntimeError) { failing.call({}) }

    read "people"
    assert_response :ok
  end

  test "the records come from the read replica where the application has one, and the log goes to the writer" do
    @apple.people.create!(first_name: "Ringo", last_name: "Starr")
    headers = token_for(@user)

    roles = roles_of_queries { get dataset_path("people", format: :ndjson), headers: headers }

    assert_equal({ "records_count" => 1 }, lines.last)
    assert_equal [ :reading ], roles.filter_map { |sql, role| role if sql.include?('FROM "people"') }.uniq
    assert_equal [ :writing ], roles.filter_map { |sql, role| role if sql.match?(/(INTO|UPDATE) "dataset_reads"/) }.uniq
  end

  test "a client that asks for the headers alone gives its turn back" do
    head dataset_path("people", format: :ndjson), headers: token_for(@user)
    assert_response :ok
    assert_empty response.body

    read "people"
    assert_response :ok
  end

  test "the parents of a batch are read together, not one for each record" do
    3.times { |n| Organization.create!(name: "Label #{n}").people.create!(first_name: "Ringo", last_name: "Starr") }

    assert_queries_match(/FROM "organizations"/, count: 1) { read "people" }
    assert_equal({ "records_count" => 3 }, lines.last)
  end

  private
    def token_for(user)
      access_token = user.sessions.create!.access_tokens.issue("reports", token: SecureRandom.base58(32), expires_at: 1.hour.from_now)
      { "Authorization" => "Bearer #{access_token.token}" }
    end

    def read(dataset, as: @user, **params)
      get dataset_path(dataset, format: :ndjson), params: params, headers: token_for(as)
    end

    def roles_of_queries(&)
      queries = []
      recording = ->(event) { queries << [ event.payload[:sql], ActiveRecord::Base.current_role ] }
      ActiveSupport::Notifications.subscribed(recording, "sql.active_record", &)
      queries
    end

    def lines = response.body.each_line.map { JSON.parse(it) }
end
