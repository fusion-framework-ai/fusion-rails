# frozen_string_literal: true

class FusionUserGenerator < Rails::Generators::Base
  include Rails::Generators::Migration

  source_root File.expand_path("templates", __dir__)

  def self.next_migration_number(dirname)
    next_migration_number = current_migration_number(dirname) + 1
    ActiveRecord::Migration.next_migration_number(next_migration_number)
  end

  def copy_users_controller
    copy_file "controllers/users_controller.rb", "app/controllers/users_controller.rb"
  end

  def copy_one_time_passcodes_controller
    copy_file "controllers/one_time_passcodes_controller.rb", "app/controllers/one_time_passcodes_controller.rb"
  end

  def copy_one_time_passcode_model
    copy_file "models/one_time_passcode.rb", "app/models/one_time_passcode.rb"
  end

  def inject_one_time_passcode_association
    inject_into_file "app/models/user.rb", after: "class User < ApplicationRecord\n" do
      "  has_many :one_time_passcodes, dependent: :destroy\n"
    end
  end

  def copy_one_time_passcode_mailer
    copy_file "mailers/one_time_passcode_mailer.rb", "app/mailers/one_time_passcode_mailer.rb"
  end

  def copy_views
    copy_file "views/layouts/auth.html.erb", "app/views/layouts/auth.html.erb"
    copy_file "views/sessions/new.html.erb", "app/views/sessions/new.html.erb"
    copy_file "views/passwords/new.html.erb", "app/views/passwords/new.html.erb"
    copy_file "views/passwords/edit.html.erb", "app/views/passwords/edit.html.erb"
    copy_file "views/users/new.html.erb", "app/views/users/new.html.erb"
    copy_file "views/one_time_passcodes/edit.html.erb", "app/views/one_time_passcodes/edit.html.erb"
    copy_file "views/one_time_passcode_mailer/send_code.html.erb", "app/views/one_time_passcode_mailer/send_code.html.erb"
    copy_file "views/one_time_passcode_mailer/send_code.text.erb", "app/views/one_time_passcode_mailer/send_code.text.erb"
  end

  def copy_one_time_passcode_migration
    migration_template "migrations/create_one_time_passcodes.rb", "db/migrate/create_one_time_passcodes.rb"
  end

  def copy_passcode_stimulus_controller
    copy_file "javascript/controllers/passcode_controller.js", "app/javascript/controllers/passcode_controller.js"
  end

  def copy_one_time_passcode_tests
    copy_file "test/models/one_time_passcode_test.rb", "test/models/one_time_passcode_test.rb"
    copy_file "test/controllers/one_time_passcodes_controller_test.rb", "test/controllers/one_time_passcodes_controller_test.rb"
    copy_file "test/fixtures/one_time_passcodes.yml", "test/fixtures/one_time_passcodes.yml"
  end

  def inject_auth_layout_into_controllers
    inject_into_file "app/controllers/sessions_controller.rb",
      after: "class SessionsController < ApplicationController\n" do
      "  layout \"auth\", only: %i[ new create ]\n"
    end

    inject_into_file "app/controllers/passwords_controller.rb",
      after: "class PasswordsController < ApplicationController\n" do
      "  layout \"auth\"\n"
    end
  end

  def inject_user_route
    routes_file = File.join(destination_root, "config/routes.rb")
    return if File.read(routes_file).include?("resource :user")

    inject_into_file "config/routes.rb", after: "Rails.application.routes.draw do\n" do
      "  resource :user\n"
    end
  end

  def inject_one_time_passcode_route
    routes_file = File.join(destination_root, "config/routes.rb")
    return if File.read(routes_file).include?("resources :one_time_passcodes")

    inject_into_file "config/routes.rb", after: "Rails.application.routes.draw do\n" do
      "  resources :one_time_passcodes, only: [:create, :edit, :update]\n"
    end
  end
end
