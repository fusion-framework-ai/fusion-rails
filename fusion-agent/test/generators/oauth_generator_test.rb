# frozen_string_literal: true

require "test_helper"
require "rails/generators"
require "rails/generators/testing/behavior"
require "rails/generators/testing/assertions"
require "generators/fusion_agent/oauth/oauth_generator"

class OauthGeneratorTest < Rails::Generators::TestCase
  tests FusionAgent::OauthGenerator
  destination File.expand_path("../tmp/oauth", __dir__)

  setup { prepare_destination }

  test "writes one migration for Doorkeeper's three tables" do
    run_generator

    assert_migration "db/migrate/create_oauth_tables.rb" do |migration|
      %w[ oauth_applications oauth_access_grants oauth_access_tokens ].each do |table|
        assert_match(/create_table :#{table}\b/, migration)
      end
    end
  end

  test "the migration has the columns Doorkeeper reads to tell that a feature is on" do
    run_generator

    assert_migration "db/migrate/create_oauth_tables.rb" do |migration|
      %w[ client_id_metadata_materialized_at code_challenge code_challenge_method resource previous_refresh_token ].each do |column|
        assert_match(/t\.\w+ :#{column}\b/, migration)
      end
    end
  end

  test "run again, it leaves the application's migration alone" do
    run_generator
    run_generator

    assert_equal 1, Dir[File.join(destination_root, "db/migrate/*_create_oauth_tables.rb")].size
  end
end
