# frozen_string_literal: true

require "generators/fusion_rails/kept_migrations"
require "generators/fusion_rails/user_concerns"

class FusionUserInvitationGenerator < Rails::Generators::Base
  include Rails::Generators::Migration
  include FusionRails::KeptMigrations
  include FusionRails::UserConcerns

  source_root File.expand_path("templates", __dir__)

  class_option :force_email, type: :boolean, default: false,
    desc: "Overwrite the invitation email views even where the app has edited them"

  def self.next_migration_number(dirname)
    next_migration_number = current_migration_number(dirname) + 1
    ActiveRecord::Migration.next_migration_number(next_migration_number)
  end

  def copy_invitation_model
    copy_file "models/user/invitation.rb", "app/models/user/invitation.rb"
  end

  # An app installing for the first time gets the table whole. One that already has it
  # from an earlier version gets the column added instead, since its create migration
  # has already run.
  def copy_invitation_migration
    unless create_migration_present?
      return migration_template "migrations/create_user_invitations.rb", "db/migrate/create_user_invitations.rb"
    end

    install_upgrade "add_user_to_user_invitations"
    install_upgrade "unique_user_on_user_invitations"
  end

  def copy_invitation_mailer
    copy_file "mailers/user/invitation_mailer.rb", "app/mailers/user/invitation_mailer.rb"
    copy_file "test/mailers/previews/user/invitation_mailer_preview.rb",
              "test/mailers/previews/user/invitation_mailer_preview.rb"
  end

  # What an invitation says is the app's to reword, so an install that would
  # overwrite an edited email leaves it alone and says so. --force-email takes the
  # gem's wording back.
  def copy_invitation_email
    %w[invite.html.erb invite.text.erb].each do |view|
      source = "views/user/invitation_mailer/#{view}"
      destination = "app/views/user/invitation_mailer/#{view}"

      if !options[:force_email] && edited?(source, destination)
        say_status :skip, "#{destination} (edited here — rerun with --force-email to take the gem's wording)", :yellow
      else
        copy_file source, destination, force: true
      end
    end
  end

  def copy_acceptance_controller
    copy_file "controllers/user_invitations/acceptances_controller.rb",
              "app/controllers/user_invitations/acceptances_controller.rb"
    copy_file "views/user_invitations/acceptances/show.html.erb",
              "app/views/user_invitations/acceptances/show.html.erb"
  end

  # Resend and Copy link, on the invitation's page.
  def copy_resend_controller
    copy_file "controllers/user_invitations/resends_controller.rb",
              "app/controllers/user_invitations/resends_controller.rb"
    copy_file "views/user/invitations/_additional_action_buttons.html.erb",
              "app/views/user/invitations/_additional_action_buttons.html.erb"
  end

  # Only this half of the routing is written out; the admin CRUD is drawn by the
  # auto-controller from the model's declaration.
  def inject_acceptance_route
    routes = File.read(File.join(destination_root, "config/routes.rb"))
    return if routes.include?("resources :user_invitations")

    block = "  resources :user_invitations, param: :token, only: [] do\n" \
            "    scope module: :user_invitations do\n" \
            "      resource :acceptance, only: [ :show, :create ]\n" \
            "    end\n" \
            "  end\n"

    # Beside the CRUD it completes, and below the engine mounts an app keeps at the
    # top of the file. Only a routes file with no auto-controller falls back to the
    # top, where nothing else is guaranteed to exist.
    if routes.include?("AutoController.draw_routes")
      inject_into_file "config/routes.rb", block, before: /^[ \t]*AutoController\.draw_routes/
    else
      inject_into_file "config/routes.rb", block, after: "Rails.application.routes.draw do\n"
    end
  end

  # Keyed by id rather than token, unlike the acceptance: the token accepts the
  # invitation, and an admin's address bar is no place for it.
  def inject_resend_route
    routes = File.read(File.join(destination_root, "config/routes.rb"))
    return if routes.include?("resource :resend")

    block = "  resources :user_invitations, only: [] do\n" \
            "    scope module: :user_invitations do\n" \
            "      resource :resend, only: :create\n" \
            "    end\n" \
            "  end\n"

    if routes.include?("AutoController.draw_routes")
      inject_into_file "config/routes.rb", block, before: /^[ \t]*AutoController\.draw_routes/
    else
      inject_into_file "config/routes.rb", block, after: "Rails.application.routes.draw do\n"
    end
  end

  # The user's half of invitations: the association, and building a user from an
  # invitation. Yours once installed, to widen with whatever else a user carries.
  def write_invitable_concern
    return if user_declares?("has_one :invitation")

    copy_file "models/user/invitable.rb", "app/models/user/invitable.rb"
    include_user_concern "Invitable"
  end

  def copy_tests
    copy_file "test/models/user/invitation_test.rb", "test/models/user/invitation_test.rb"
    copy_file "test/integration/user_invitations/accepts_invitation_test.rb",
              "test/integration/user_invitations/accepts_invitation_test.rb"
    copy_file "test/integration/user_invitations/admin_invites_user_test.rb",
              "test/integration/user_invitations/admin_invites_user_test.rb"
    copy_file "test/fixtures/user/invitations.yml", "test/fixtures/user/invitations.yml"
    copy_file "test/controllers/user_invitations/caching_test.rb", "test/controllers/user_invitations/caching_test.rb"
    copy_file "test/system/user_invitations/copying_an_invitation_link_test.rb",
              "test/system/user_invitations/copying_an_invitation_link_test.rb"
  end

  def inject_user_fixtures
    fixtures = "test/fixtures/users.yml"
    return unless File.exist?(File.join(destination_root, fixtures))
    return if File.read(File.join(destination_root, fixtures)).include?("role: admin")

    append_to_file fixtures do
      <<~YAML

        admin:
          email_address: admin@example.com
          password_digest: <%= BCrypt::Password.create("password") %>
          role: admin
      YAML
    end
  end

  private
    def create_migration_present? = migration_present?("create_user_invitations")

    # Guarded by name, not by --force: a migration already written may already have run,
    # and re-issuing it under a new timestamp orphans the version the database recorded.
    def install_upgrade(name)
      return if migration_present?(name)

      migration_template "migrations/#{name}.rb", "db/migrate/#{name}.rb"
    end

    def migration_present?(name)
      Dir.glob(File.join(destination_root, "db/migrate/*_#{name}.rb")).any?
    end

    def edited?(source, destination)
      path = File.join(destination_root, destination)
      File.exist?(path) && File.read(path) != File.read(File.join(self.class.source_root, source))
    end
end
