# frozen_string_literal: true

require "test_helper"
require "active_record"
require "fusion_uuid_keys"
require "fusion_uuid_keys/sqlite_uuid"
require "fusion_uuid_keys/suppress_postgres_uuid_default"

# A record gets a UUIDv7 id, whether it is created or bulk inserted, and SQLite
# stores it as a uuid column. The suite runs without a database, so this test opens
# SQLite in memory and installs the gem's patches itself, as the railtie does in an
# application.
class UuidKeysTest < ActiveSupport::TestCase
  ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
  FusionUuidKeys::SqliteUuid.install
  ActiveRecord::Base.singleton_class.prepend(FusionUuidKeys::PrimaryKeyDefault)
  ActiveRecord::InsertAll.prepend(FusionUuidKeys::BulkInsertDefault)

  ActiveRecord::Schema.define do
    create_table :products, id: :uuid, force: true do |t|
      t.string :name
      t.string :sku
      t.index :sku, unique: true
    end
    create_table :counters, force: true do |t|
      t.string :name
    end
  end

  class Product < ActiveRecord::Base; end
  class Counter < ActiveRecord::Base; end

  UUID_V7 = /\A\h{8}-\h{4}-7\h{3}-\h{4}-\h{12}\z/

  setup { Product.delete_all }

  test "create gives a record a UUIDv7 id" do
    assert_match UUID_V7, Product.create!(name: "Lamp", sku: "L1").id
  end

  test "SQLite types the column uuid and reads only a well-formed id" do
    assert_equal :uuid, Product.columns_hash["id"].type
    assert_equal "uuid", Product.columns_hash["id"].sql_type
    assert_nil Product.new(id: "not-a-uuid").id
    assert_equal "0190a6b4-1c2d-7e3f-8a9b-0c1d2e3f4a5b", Product.new(id: "0190A6B4-1C2D-7E3F-8A9B-0C1D2E3F4A5B").id
  end

  # Postgres would fill the id with gen_random_uuid(), a v4, before the model's
  # UUIDv7 default could; a uuid primary key is created without that default.
  test "a uuid primary key is declared without a database default, unless one is given" do
    definition = Class.new { def primary_key(_name, _type = :primary_key, **options) = options }
    definition.prepend(FusionUuidKeys::SuppressPostgresUuidDefault)

    assert_equal({ default: nil }, definition.new.primary_key(:id, :uuid))
    assert_equal({ default: "gen_random_uuid()" }, definition.new.primary_key(:id, :uuid, default: "gen_random_uuid()"))
    assert_equal({}, definition.new.primary_key(:id, :bigint))
  end

  test "insert_all gives each row a UUIDv7 id" do
    Product.insert_all([ { name: "Chair", sku: "C1" }, { name: "Table", sku: "T1" } ])

    assert_equal 2, Product.count
    Product.pluck(:id).each { |id| assert_match UUID_V7, id }
  end

  test "insert, insert! and upsert give a row an id too" do
    Product.insert({ name: "Chair", sku: "C1" })
    Product.insert!({ name: "Table", sku: "T1" })
    Product.upsert({ name: "Desk", sku: "D1" }, unique_by: :sku)

    assert_equal 3, Product.count
    Product.pluck(:id).each { |id| assert_match UUID_V7, id }
  end

  test "a row that carries an id keeps it" do
    id = "0198c2f4-5a1e-7c3b-9d2e-4f6a8b0c1d2e"
    Product.insert_all([ { id: id, name: "Chair", sku: "C1" } ])

    assert_equal [ id ], Product.pluck(:id)
  end

  test "upsert_all updates the row it matches and keeps that row's id" do
    Product.insert_all([ { name: "Chair", sku: "C1" } ])
    id = Product.sole.id
    Product.upsert_all([ { name: "Armchair", sku: "C1" } ], unique_by: :sku)

    assert_equal [ [ id, "Armchair" ] ], Product.pluck(:id, :name)
  end

  test "a table with an integer key is left to the database" do
    Counter.insert_all([ { name: "visits" } ])

    assert_kind_of Integer, Counter.sole.id
  end
end
