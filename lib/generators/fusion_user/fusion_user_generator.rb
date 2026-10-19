# frozen_string_literal: true

require "generators/fusion_rails/kept_migrations"
require "generators/fusion_rails/application_mailer_callback"

class FusionUserGenerator < Rails::Generators::Base
  include Rails::Generators::Migration
  include FusionRails::KeptMigrations
  include FusionRails::ApplicationMailerCallback

  source_root File.expand_path("templates", __dir__)

  def self.next_migration_number(dirname)
    next_migration_number = current_migration_number(dirname) + 1
    ActiveRecord::Migration.next_migration_number(next_migration_number)
  end

  def copy_users_controller
    copy_file "controllers/users_controller.rb", "app/controllers/users_controller.rb"
  end

  def copy_dashboards_controller
    copy_file "controllers/user/dashboards_controller.rb", "app/controllers/user/dashboards_controller.rb"
  end

  def copy_one_time_passcodes_controller
    copy_file "controllers/user/one_time_passcodes_controller.rb", "app/controllers/user/one_time_passcodes_controller.rb"
  end

  # Signing up proves the address with a passcode before the account exists.
  def copy_sign_ups_controller
    copy_file "controllers/user/sign_ups_controller.rb", "app/controllers/user/sign_ups_controller.rb"
  end

  # Sign in with Google returns here from the google_sign_in gem's callback.
  def copy_google_sign_in
    copy_file "controllers/user/google_sign_ins_controller.rb", "app/controllers/user/google_sign_ins_controller.rb"
    copy_file "config/initializers/google_sign_in.rb", "config/initializers/google_sign_in.rb"
  end

  # The settings for how people get in, and the one place that reads them.
  def copy_sign_up_settings
    copy_file "config/initializers/fusion_user.rb", "config/initializers/fusion_user.rb"
    copy_file "models/user/sign_up.rb", "app/models/user/sign_up.rb"
  end

  def copy_one_time_passcode_model
    copy_file "models/user/one_time_passcode.rb", "app/models/user/one_time_passcode.rb"
  end

  def inject_one_time_passcode_association
    inject_into_file "app/models/user.rb", after: "class User < ApplicationRecord\n" do
      "  has_many :one_time_passcodes, class_name: \"User::OneTimePasscode\", dependent: :destroy\n"
    end
  end

  def inject_user_model_validations
    user_model = "app/models/user.rb"
    content = File.read(File.join(destination_root, user_model))

    unless content.include?("validates :password, length:")
      inject_into_file user_model, after: "has_secure_password\n" do
        "  validates :password, length: { minimum: 12 }, allow_nil: true\n"
      end
    end

    unless content.include?("case_sensitive: false")
      gsub_file user_model,
        /validates :email_address,.*uniqueness: true/,
        "validates :email_address, format: { with: URI::MailTo::EMAIL_REGEXP }, uniqueness: { case_sensitive: false }"
    end
  end

  def inject_user_role_enum
    user_model = "app/models/user.rb"
    return if File.read(File.join(destination_root, user_model)).include?("enum :role")

    inject_into_file user_model, after: "has_secure_password\n" do
      <<~RUBY.indent(2)
        # prefix: avoids colliding with ActiveRecord's reserved `readonly?`.
        enum :role, { admin: "admin", member: "member", readonly: "readonly" }, default: :member, prefix: true

        def admin? = role_admin?
      RUBY
    end
  end

  # Each role the enum names becomes a check a policy can name: `visible_to :member`.
  # Without it, an app that has no invitations has no role checks at all.
  def inject_role_hierarchy
    user_model = "app/models/user.rb"
    return if File.read(File.join(destination_root, user_model)).include?("role_hierarchy")

    inject_into_file user_model, after: /enum :role.*\n/ do
      "  role_hierarchy admin: %i[member], member: %i[readonly]\n"
    end
  end

  # Users appear in the dropdown of any record that belongs to one, which lists
  # only what a policy shows: active users, to members and to the roles above them.
  # No auto controller edits users, so the other verbs stay refused.
  def inject_user_policy
    user_model = "app/models/user.rb"
    return if File.read(File.join(destination_root, user_model)).match?(/^\s*policy\b/)

    inject_into_file user_model, after: "def admin? = role_admin?\n" do
      <<~RUBY.indent(2)

        policy do
          visible_to do
            ruby { |user| user&.has_role?(:member) && !deactivated? }
            sql  { |user| user&.has_role?(:member) ? active : none }
          end
        end
      RUBY
    end
  end

  def copy_role_migration
    migration_template "migrations/add_role_to_users.rb", "db/migrate/add_role_to_users.rb"
  end

  # A user who leaves is deactivated, not deleted: they can no longer sign in, and what
  # they wrote keeps them as its author. A deactivated user is never reactivated; a
  # person who comes back signs up, or is invited, as a new user with the same address.
  def inject_user_deactivation
    user_model = "app/models/user.rb"
    return if File.read(File.join(destination_root, user_model)).include?("def deactivate\n")

    inject_into_file user_model, before: /^end\s*\z/ do
      <<~RUBY.indent(2)

        # Deleting a user is for erasing their data. One who leaves is deactivated, for good.
        scope :active, -> { where(deactivated_at: nil) }

        # An address belongs to one active user. A deactivated user keeps theirs, so what
        # they wrote still shows it, and the address is free to sign up again.
        validates :email_address, uniqueness: { conditions: -> { active } }

        def deactivated? = deactivated_at.present?

        # Signs them out everywhere and takes away every way back in.
        def deactivate
          transaction do
            sessions.destroy_all
            one_time_passcodes.delete_all
            access_tokens.delete_all if respond_to?(:access_tokens)
            update!(deactivated_at: Time.current)
          end
        end
      RUBY
    end
  end

  def copy_deactivation_migration
    migration_template "migrations/add_deactivated_at_to_users.rb", "db/migrate/add_deactivated_at_to_users.rb"
  end

  def copy_users_page
    copy_file "controllers/admin/users_controller.rb", "app/controllers/admin/users_controller.rb"
    copy_file "views/admin/users/_additional_action_buttons.html.erb", "app/views/admin/users/_additional_action_buttons.html.erb"
  end

  # A deactivated user's password, and their address for a reset, no longer find them.
  def inject_active_users_into_sign_in
    gsub_file "app/controllers/sessions_controller.rb", "User.authenticate_by(", "User.active.authenticate_by("
    gsub_file "app/controllers/passwords_controller.rb",
      "User.find_by(email_address: params[:email_address])", "User.active.find_by(email_address: params[:email_address])"
  end

  def inject_users_page_routes
    routes_file = File.join(destination_root, "config/routes.rb")
    return if File.read(routes_file).include?("resources :users, only: %i[ index show destroy ]")

    inject_into_file "config/routes.rb", after: "Rails.application.routes.draw do\n" do
      "  namespace :admin do\n" \
      "    resources :users, only: %i[ index show destroy ]\n" \
      "  end\n"
    end
  end

  # The Users page is an admin's, so its link sits in the user menu, shown to admins.
  def inject_users_link_into_user_menu
    menu = "app/views/layouts/navbar/_user.html.erb"
    return unless File.exist?(File.join(destination_root, menu))
    return if File.read(File.join(destination_root, menu)).include?("admin_users_path")

    inject_into_file menu, before: "        <li>\n          <%= button_to session_path" do
      "        <% if Current.user.admin? %>\n" \
      "          <li><%= link_to \"Users\", admin_users_path %></li>\n" \
      "        <% end %>\n"
    end
  end

  def copy_one_time_passcode_mailer
    copy_file "mailers/user/one_time_passcode_mailer.rb", "app/mailers/user/one_time_passcode_mailer.rb"
    copy_file "mailers/user/sign_up_mailer.rb", "app/mailers/user/sign_up_mailer.rb"
  end

  def copy_mailer_layout
    copy_file "views/layouts/mailer.html.erb", "app/views/layouts/mailer.html.erb"
  end

  def copy_google_logo
    copy_file "images/google_g_logo.svg", "app/assets/images/google_g_logo.svg"
  end

  def copy_one_time_passcode_mailer_preview
    copy_file "test/mailers/previews/user/one_time_passcode_mailer_preview.rb",
              "test/mailers/previews/user/one_time_passcode_mailer_preview.rb"
  end

  # Every email goes from the one address in the environment, in every environment.
  def set_default_from_address
    gsub_file "app/mailers/application_mailer.rb", /default from:.*$/, 'default from: ENV["MAILER_FROM_ADDRESS"]'
  end

  def inject_logo_attachment_into_application_mailer
    add_application_mailer_callback "before_action :attach_logo", <<~RUBY
      # Email carries no stylesheet, so it cannot color the inline mark every page
      # renders. It attaches the raster drawn from that same partial instead.
      def attach_logo
        attachments.inline["logo.png"] = File.read(FusionRails.logo_raster)
      end
    RUBY
  end

  def copy_views
    copy_file "views/layouts/auth.html.erb", "app/views/layouts/auth.html.erb"
    copy_file "views/sessions/new.html.erb", "app/views/sessions/new.html.erb"
    copy_file "views/passwords/new.html.erb", "app/views/passwords/new.html.erb"
    copy_file "views/passwords/edit.html.erb", "app/views/passwords/edit.html.erb"
    copy_file "views/users/new.html.erb", "app/views/users/new.html.erb"
    copy_file "views/user/dashboards/show.html.erb", "app/views/user/dashboards/show.html.erb"
    copy_file "views/user/one_time_passcodes/edit.html.erb", "app/views/user/one_time_passcodes/edit.html.erb"
    copy_file "views/user/sign_ups/edit.html.erb", "app/views/user/sign_ups/edit.html.erb"
    copy_file "views/user/sign_up_mailer/account_exists.html.erb", "app/views/user/sign_up_mailer/account_exists.html.erb"
    copy_file "views/user/sign_up_mailer/account_exists.text.erb", "app/views/user/sign_up_mailer/account_exists.text.erb"
    copy_file "views/user/one_time_passcode_mailer/send_code.html.erb", "app/views/user/one_time_passcode_mailer/send_code.html.erb"
    copy_file "views/user/one_time_passcode_mailer/send_code.text.erb", "app/views/user/one_time_passcode_mailer/send_code.text.erb"
  end

  def copy_one_time_passcode_migration
    migration_template "migrations/create_user_one_time_passcodes.rb", "db/migrate/create_user_one_time_passcodes.rb"
  end

  def copy_passcode_stimulus_controller
    copy_file "javascript/controllers/passcode_controller.js", "app/javascript/controllers/passcode_controller.js"
  end

  def copy_login_form_stimulus_controller
    copy_file "javascript/controllers/login_form_controller.js", "app/javascript/controllers/login_form_controller.js"
  end

  def copy_password_visibility_stimulus_controller
    copy_file "javascript/controllers/password_visibility_controller.js", "app/javascript/controllers/password_visibility_controller.js"
  end

  def inject_css_animations
    css_file = "app/assets/tailwind/application.css"
    return unless File.exist?(File.join(destination_root, css_file))
    return if File.read(File.join(destination_root, css_file)).include?("animate-shake-x")

    append_to_file css_file do
      <<~CSS

        @keyframes shakeX {
          from, to                    { transform: translate3d(0, 0, 0); }
          10%, 30%, 50%, 70%, 90%     { transform: translate3d(-6px, 0, 0); }
          20%, 40%, 60%, 80%          { transform: translate3d(6px, 0, 0); }
        }
        .animate-shake-x {
          animation: shakeX 0.35s ease-in-out both;
        }

        @keyframes fadeInDown {
          from { opacity: 0; transform: translateY(-16px); }
          to   { opacity: 1; transform: translateY(0); }
        }
        .animate-fade-in-down {
          animation: fadeInDown 0.35s ease-out both;
        }
      CSS
    end
  end

  # A session nobody uses for two weeks ends, and the cookie that names it no longer
  # signs in. Rails' sessions otherwise last as long as the cookie, which is 20 years.
  def inject_session_expiry
    session_model = "app/models/session.rb"
    unless File.read(File.join(destination_root, session_model)).include?("INACTIVITY_LIMIT")
      inject_into_file session_model, after: "belongs_to :user\n" do
        <<~RUBY.indent(2)

          # A session nobody has used for this long is over.
          INACTIVITY_LIMIT = 2.weeks

          scope :active, -> { where(updated_at: INACTIVITY_LIMIT.ago..) }

          # Records that the session is in use. Once an hour keeps it alive and spares a
          # write on every request.
          def resume
            touch if updated_at.before?(1.hour.ago)
            self
          end
        RUBY
      end
    end

    gsub_file "app/controllers/concerns/authentication.rb",
      "Session.find_by(id: cookies.signed[:session_id])",
      "Session.active.find_by(id: cookies.signed[:session_id])&.resume"
  end

  # The code a person types in signs them in, and its name matches none of the words
  # Rails filters, so without this line every code reaches the log.
  def filter_one_time_passcode_from_logs
    initializer = "config/initializers/filter_parameter_logging.rb"
    return unless File.exist?(File.join(destination_root, initializer))
    return if File.read(File.join(destination_root, initializer)).include?(":user_provided_code")

    append_to_file initializer, <<~RUBY

      # The one time passcode a person types in to sign in.
      Rails.application.config.filter_parameters += [ :user_provided_code ]
    RUBY
  end

  def copy_one_time_passcode_tests
    copy_file "test/models/user/one_time_passcode_test.rb", "test/models/user/one_time_passcode_test.rb"
    copy_file "test/controllers/user/one_time_passcodes_controller_test.rb", "test/controllers/user/one_time_passcodes_controller_test.rb"
    copy_file "test/fixtures/user/one_time_passcodes.yml", "test/fixtures/user/one_time_passcodes.yml"
    copy_file "test/integration/session_expiry_test.rb", "test/integration/session_expiry_test.rb"
    copy_file "test/integration/user_deactivation_test.rb", "test/integration/user_deactivation_test.rb"
    copy_file "test/integration/sign_up_test.rb", "test/integration/sign_up_test.rb"
    copy_file "test/integration/google_sign_in_test.rb", "test/integration/google_sign_in_test.rb"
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

  def inject_sessions_controller_open_panel
    inject_into_file "app/controllers/sessions_controller.rb",
      after: "def new\n" do
      "    @open_panel = params[:panel]\n"
    end
  end

  def inject_sessions_controller_create_failure
    gsub_file "app/controllers/sessions_controller.rb",
      /redirect_to new_session_path.*alert.*Try another email[^"]*"/,
      "flash.now[:alert] = \"Try another email or password.\"\n      @open_panel = \"password\"\n      render :new, status: :unprocessable_entity"
  end

  # The stock sign-in test asserts the redirect the step above took away.
  def inject_sessions_controller_test_create_failure
    gsub_file "test/controllers/sessions_controller_test.rb",
      /(test "create with invalid credentials" do\n[^\n]*\n\n\s*)assert_redirected_to new_session_path/,
      '\1assert_response :unprocessable_entity'
  end

  # The stock reset test picks a three-letter password, which the minimum this
  # generator puts on the model would reject.
  def inject_passwords_controller_test_update
    gsub_file "test/controllers/passwords_controller_test.rb",
      'password: "new", password_confirmation: "new"',
      'password: "a-new-long-password", password_confirmation: "a-new-long-password"'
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
      "  namespace :user do\n    resources :one_time_passcodes, only: [:create, :edit, :update]\n  end\n"
    end
  end

  # The second step of signing up sits in the namespace the step above wrote.
  def inject_sign_up_route
    routes_file = File.join(destination_root, "config/routes.rb")
    return if File.read(routes_file).include?("resources :sign_ups")

    inject_into_file "config/routes.rb", "    resources :sign_ups, only: [:edit, :update]\n", after: "  namespace :user do\n"
  end

  def inject_google_sign_in_route
    routes_file = File.join(destination_root, "config/routes.rb")
    return if File.read(routes_file).include?("resource :google_sign_in")

    inject_into_file "config/routes.rb", "    resource :google_sign_in, only: :show\n", after: "  namespace :user do\n"
  end

  # The dashboard sits in the namespace the step above wrote.
  def inject_dashboard_route
    routes_file = File.join(destination_root, "config/routes.rb")
    return if File.read(routes_file).include?("resource :dashboard")

    inject_into_file "config/routes.rb", "    resource :dashboard, only: :show\n", after: "  namespace :user do\n"
  end

  # rails new leaves root commented out, and the Rails authentication generator sends
  # a signed-in person to root_url. The user's page is the root until the app names
  # one; an app that already has a root keeps it.
  def inject_root_route
    routes_file = File.join(destination_root, "config/routes.rb")
    content = File.read(routes_file)
    return if content.match?(/^\s*root\b/)

    if content.include?("  # root \"posts#index\"\n")
      gsub_file "config/routes.rb", "  # root \"posts#index\"\n", "  root \"users#show\"\n"
    else
      inject_into_file "config/routes.rb", "  root \"users#show\"\n", after: "Rails.application.routes.draw do\n"
    end
  end
end
