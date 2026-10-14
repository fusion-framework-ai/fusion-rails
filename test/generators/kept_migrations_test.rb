# frozen_string_literal: true

require "test_helper"
require "active_record"
require "rails/generators"
require "rails/generators/testing/behavior"
require "rails/generators/testing/assertions"
require "generators/fusion_change/fusion_change_generator"

# fusion_rails:install runs every generator with --force. A migration the app already
# has may already have run, so --force must not write it again under a new timestamp.
class KeptMigrationsTest < Rails::Generators::TestCase
  tests FusionChangeGenerator
  destination File.expand_path("../tmp", __dir__)

  EARLIER = "db/migrate/20250101000000_create_changes.rb"

  setup do
    prepare_destination
    FileUtils.mkdir_p(File.join(destination_root, "app/models"))
    File.write(File.join(destination_root, "app/models/application_record.rb"),
      "class ApplicationRecord < ActiveRecord::Base\n  primary_abstract_class\nend\n")
    FileUtils.mkdir_p(File.join(destination_root, "db/migrate"))
    File.write(File.join(destination_root, EARLIER), "# an earlier version, already run\n")
  end

  test "an existing migration of the same name is kept under --force" do
    run_generator [ "--force" ]

    assert_file EARLIER, "# an earlier version, already run\n"
    assert_equal [ EARLIER ], Dir.glob("db/migrate/*_create_changes.rb", base: destination_root)
  end

  test "every generator that writes a migration keeps the ones already written" do
    generators = Dir[File.expand_path("../../lib/generators/**/*_generator.rb", __dir__)]
      .select { |file| File.read(file).include?("migration_template") }

    assert_not_empty generators
    generators.each do |file|
      assert File.read(file).include?("include FusionRails::KeptMigrations"),
        "#{File.basename(file)} writes a migration without FusionRails::KeptMigrations"
    end
  end
end
