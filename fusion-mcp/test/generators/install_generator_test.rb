# frozen_string_literal: true

require "test_helper"
require "rails/generators"
require "rails/generators/testing/behavior"
require "rails/generators/testing/assertions"
require "generators/fusion_mcp/install/install_generator"

class InstallGeneratorTest < Rails::Generators::TestCase
  tests FusionMcp::InstallGenerator
  destination File.expand_path("../tmp/install", __dir__)
  arguments %w[ --skip-claude-rules ]

  setup do
    prepare_destination
    FileUtils.mkdir_p File.join(destination_root, "config")
    File.write File.join(destination_root, "config/routes.rb"), "Rails.application.routes.draw do\n  AutoController.draw_routes(self)\nend\n"
  end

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

  test "draws the endpoint's routes once, before the auto controllers' routes" do
    run_generator
    run_generator

    assert_file "config/routes.rb", /draw do\n  Fusion::Mcp\.draw_routes\(self\)\n\n  AutoController\.draw_routes\(self\)/
    assert_equal 1, File.read(File.join(destination_root, "config/routes.rb")).scan("Fusion::Mcp.draw_routes").size
  end

  test "copies the Tailwind safelist of the gem's pages" do
    run_generator

    assert_file "app/views/layouts/fusion-mcp.safelist.html", /Connected apps/
  end
end
