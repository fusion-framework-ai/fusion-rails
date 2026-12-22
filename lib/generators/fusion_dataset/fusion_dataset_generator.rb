# frozen_string_literal: true

require "generators/fusion_rails/kept_migrations"

# Datasets, which a companion service reads as the user who opened it. Runs after
# fusion_companion_service, whose token a read needs. The endpoint is the gem's own, so an
# application holds its datasets, the record of each read, and the route.
class FusionDatasetGenerator < Rails::Generators::Base
  include Rails::Generators::Migration
  include FusionRails::KeptMigrations

  source_root File.expand_path("templates", __dir__)

  def self.next_migration_number(dirname)
    next_migration_number = current_migration_number(dirname) + 1
    ActiveRecord::Migration.next_migration_number(next_migration_number)
  end

  def refuse_without_companion_services
    return if File.exist?(File.join(destination_root, "app/models/session/access_token.rb"))

    raise Thor::Error, "app/models/session/access_token.rb is missing. Run `rails generate fusion_companion_service` first."
  end

  # The route below would answer for the pages of a model of that name.
  def refuse_an_application_with_its_own_datasets
    return unless File.exist?(File.join(destination_root, "app/models/dataset.rb"))

    raise Thor::Error, "app/models/dataset.rb has the address /datasets already. Rename the model first."
  end

  def copy_application_dataset
    copy_file "datasets/application_dataset.rb", "app/datasets/application_dataset.rb"
  end

  def copy_dataset_read
    copy_file "models/dataset_read.rb", "app/models/dataset_read.rb"
    migration_template "migrations/create_dataset_reads.rb", "db/migrate/create_dataset_reads.rb"
  end

  # Beside the CRUD the auto-controller draws, or at the top of a file that has none.
  def inject_route
    routes = File.read(File.join(destination_root, "config/routes.rb"))
    return if routes.include?("fusion_rails/datasets")

    route = "  resources :datasets, only: :show, param: :name, controller: \"fusion_rails/datasets\"\n"
    if routes.include?("AutoController.draw_routes")
      inject_into_file "config/routes.rb", route, before: /^[ \t]*AutoController\.draw_routes/
    else
      inject_into_file "config/routes.rb", route, after: "Rails.application.routes.draw do\n"
    end
  end

  def copy_test
    copy_file "test/integration/dataset_reads_test.rb", "test/integration/dataset_reads_test.rb"
  end

  def report
    say_status :next, "run bin/rails db:migrate, then declare each dataset in app/datasets", :green
  end
end
