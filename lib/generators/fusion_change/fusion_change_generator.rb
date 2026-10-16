# frozen_string_literal: true

require "rails/generators"
require "rails/generators/active_record"
require "generators/fusion_rails/kept_migrations"

class FusionChangeGenerator < Rails::Generators::Base
  include ActiveRecord::Generators::Migration
  include FusionRails::KeptMigrations

  source_root File.expand_path("templates", __dir__)

  def copy_change_model
    copy_file "models/change.rb", "app/models/change.rb"
  end

  def copy_change_trackable_concern
    copy_file "models/concerns/change_trackable.rb", "app/models/concerns/change_trackable.rb"
  end

  def inject_change_trackable_into_application_record
    application_record = File.join(destination_root, "app/models/application_record.rb")
    return if File.read(application_record).include?("ChangeTrackable")

    inject_into_file "app/models/application_record.rb", after: "primary_abstract_class\n" do
      "  include ChangeTrackable\n"
    end
  end

  def copy_change_view
    copy_file "views/changes/_change.html.erb", "app/views/changes/_change.html.erb"
  end

  def copy_change_test
    copy_file "test/models/change_test.rb", "test/models/change_test.rb"
    copy_file "test/tasks/fusion_change_filter_test.rb", "test/tasks/fusion_change_filter_test.rb"
  end

  def copy_migration
    migration_template "migration/create_changes.rb.erb", "db/migrate/create_changes.rb"
  end
end
