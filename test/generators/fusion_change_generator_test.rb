# frozen_string_literal: true

require "test_helper"
# The generator stamps a migration, so this file needs the constant the rest of the
# suite deliberately runs without.
require "active_record"
require "rails/generators"
require "rails/generators/testing/behavior"
require "rails/generators/testing/assertions"
require "generators/fusion_change/fusion_change_generator"

class FusionChangeGeneratorTest < Rails::Generators::TestCase
  tests FusionChangeGenerator
  destination File.expand_path("../tmp", __dir__)

  setup do
    prepare_destination
    FileUtils.mkdir_p(File.join(destination_root, "app/models"))
    File.write(File.join(destination_root, "app/models/application_record.rb"),
      "class ApplicationRecord < ActiveRecord::Base\n  primary_abstract_class\nend\n")
  end

  test "copies the change model, its concern, its partial, its test and a migration" do
    run_generator

    assert_file "app/models/change.rb", /def value_for/
    assert_file "app/models/concerns/change_trackable.rb"
    assert_file "app/views/changes/_change.html.erb", /presented_changes/
    assert_file "test/models/change_test.rb"
    assert_migration "db/migrate/create_changes.rb", /create_table :changes/
  end

  test "every model tracks its changes, once however often it runs" do
    2.times { run_generator }

    assert_file "app/models/application_record.rb" do |record|
      assert_equal 1, record.scan("include ChangeTrackable").size
    end
  end
end
