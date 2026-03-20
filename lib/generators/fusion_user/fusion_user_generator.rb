# frozen_string_literal: true

class FusionUserGenerator < Rails::Generators::Base
  source_root File.expand_path("templates", __dir__)

  def copy_users_controller
    copy_file "controllers/users_controller.rb", "app/controllers/users_controller.rb"
  end

  def copy_views
    copy_file "views/layouts/auth.html.erb", "app/views/layouts/auth.html.erb"
    copy_file "views/sessions/new.html.erb", "app/views/sessions/new.html.erb"
    copy_file "views/passwords/new.html.erb", "app/views/passwords/new.html.erb"
    copy_file "views/passwords/edit.html.erb", "app/views/passwords/edit.html.erb"
    copy_file "views/users/new.html.erb", "app/views/users/new.html.erb"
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
end
