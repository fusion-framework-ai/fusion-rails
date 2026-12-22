# frozen_string_literal: true

require "generators/fusion_rails/kept_migrations"

# A companion service, such as a reporting server on its own hostname, signs a user in
# through this application and reads its data as that user. Runs after fusion_user, whose
# sessions the access hangs off. Every step is safe to run again.
class FusionCompanionServiceGenerator < Rails::Generators::Base
  include Rails::Generators::Migration
  include FusionRails::KeptMigrations

  source_root File.expand_path("templates", __dir__)

  SESSION_MODEL = "app/models/session.rb"
  SETTINGS = "config/initializers/fusion_user.rb"

  def self.next_migration_number(dirname)
    next_migration_number = current_migration_number(dirname) + 1
    ActiveRecord::Migration.next_migration_number(next_migration_number)
  end

  # Before anything is written. Access ends when its session does, so the Session has to
  # know which sessions are active.
  def refuse_without_fusion_users_sessions
    return if read(SESSION_MODEL).include?("scope :active") && read(SETTINGS).include?("config.fusion_user")

    raise Thor::Error, "#{SESSION_MODEL} has no `active` scope, or #{SETTINGS} is missing. " \
                       "Run `rails generate authentication` and `rails generate fusion_user` first."
  end

  def copy_models
    copy_file "models/companion_service.rb", "app/models/companion_service.rb"
    copy_file "models/session/access_token.rb", "app/models/session/access_token.rb"
  end

  def copy_migration
    migration_template "migrations/create_session_access_tokens.rb", "db/migrate/create_session_access_tokens.rb"
  end

  def inject_access_tokens_association
    return if read(SESSION_MODEL).include?("has_many :access_tokens")

    inject_into_file SESSION_MODEL, "  has_many :access_tokens, class_name: \"Session::AccessToken\", dependent: :destroy\n",
      after: "belongs_to :user\n"
  end

  def copy_controllers
    copy_file "controllers/companion_services/sign_ins_controller.rb", "app/controllers/companion_services/sign_ins_controller.rb"
    copy_file "controllers/companion_services/access_tokens_controller.rb", "app/controllers/companion_services/access_tokens_controller.rb"
  end

  ROUTES = <<-RUBY
  resources :companion_services, only: [], param: :name do
    scope module: :companion_services do
      resource :sign_in, only: :show
      resource :access_token, only: %i[ create update ]
    end
  end
  RUBY

  # Beside the CRUD the auto-controller draws, or at the top of a file that has none.
  def inject_routes
    routes = read("config/routes.rb")
    return if routes.include?("resources :companion_services")

    if routes.include?("AutoController.draw_routes")
      inject_into_file "config/routes.rb", ROUTES, before: /^[ \t]*AutoController\.draw_routes/
    else
      inject_into_file "config/routes.rb", ROUTES, after: "Rails.application.routes.draw do\n"
    end
  end

  def inject_setting
    return if read(SETTINGS).include?("companion_services")

    inject_into_file SETTINGS, <<-RUBY, before: /^end\s*\z/

  # The servers that sign a user in through this application and read its data as that
  # user: the address a browser returns to, and the secret the server proves itself with.
  # One without both is off.
  config.fusion_user.companion_services = {
    # reports: { return_to: ENV["REPORTS_RETURN_TO"], secret: ENV["REPORTS_SECRET"] }
  }
    RUBY
  end

  def copy_test
    copy_file "test/integration/companion_service_test.rb", "test/integration/companion_service_test.rb"
  end

  def report
    say_status :next, "run bin/rails db:migrate, then register each companion service in #{SETTINGS}", :green
  end

  private
    def read(path)
      file = File.join(destination_root, path)
      File.exist?(file) ? File.read(file) : ""
    end
end
