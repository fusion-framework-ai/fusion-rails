require "test_helper"

# On Postgres the Solid stores share the application's database, each in a schema of
# its own, so their tables stay out of public and out of the primary schema dump.
class SolidLayoutTest < ActiveSupport::TestCase
  test "in production the queue, cache and cable share the primary database, each in its own schema" do
    production = ActiveRecord::Base.configurations.configs_for(env_name: "production").index_by(&:name)
    paths = production.transform_values { |config| config.configuration_hash[:schema_search_path] }

    assert_equal({ "primary" => "public", "cache" => "solid_cache", "queue" => "solid_queue", "cable" => "solid_cable" }, paths)
    assert_equal 1, production.values.map { |config| config.configuration_hash[:url] }.uniq.size
  end

  test "public holds no Solid table" do
    assert_empty ActiveRecord::Base.connection.tables.grep(/\Asolid_/)
  end
end
