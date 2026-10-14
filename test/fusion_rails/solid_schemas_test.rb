# frozen_string_literal: true

require "test_helper"
require "active_record"
require "active_record/database_configurations"
require "fusion_rails/solid_schemas"

# db:create_solid_schemas creates a Solid store's schema only where a connection of the
# environment names it in schema_search_path.
class SolidSchemasTest < ActiveSupport::TestCase
  test "the one-database layout gets a schema for each store its connections name" do
    production = configs(
      primary: { database: "app", schema_search_path: "public" },
      cache: { database: "app", schema_search_path: "solid_cache" },
      queue: { database: "app", schema_search_path: "solid_queue" },
      cable: { database: "app", schema_search_path: "solid_cable" }
    )

    schemas = FusionRails::SolidSchemas.by_database(production)

    assert_equal [ "primary" ], schemas.keys.map(&:name)
    assert_equal %w[ solid_cache solid_queue solid_cable ], schemas.values.sole
  end

  test "development, with a cable connection only, gets solid_cable and nothing else" do
    development = configs(
      primary: { database: "app_development", schema_search_path: "public" },
      cable: { database: "app_development", schema_search_path: "solid_cable" }
    )

    assert_equal [ %w[ solid_cable ] ], FusionRails::SolidSchemas.by_database(development).values
  end

  test "an app with a database for each store gets no schemas" do
    four_databases = configs(
      primary: { database: "app" },
      cache: { database: "app_cache" },
      queue: { database: "app_queue" },
      cable: { database: "app_cable" }
    )

    assert_empty FusionRails::SolidSchemas.by_database(four_databases)
  end

  test "a database other than Postgres gets no schemas" do
    sqlite = configs(primary: { adapter: "sqlite3", database: "storage/app.sqlite3", schema_search_path: "solid_cable" })

    assert_empty FusionRails::SolidSchemas.by_database(sqlite)
  end

  private
    def configs(connections)
      connections = connections.transform_values { |config| { adapter: "postgresql" }.merge(config) }
      ActiveRecord::DatabaseConfigurations.new("production" => connections).configs_for(env_name: "production")
    end
end
