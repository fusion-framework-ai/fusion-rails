# frozen_string_literal: true

require "rails/generators"
require "rails/generators/active_record"
require "generators/fusion_rails/kept_migrations"

class FusionEmailTrackingGenerator < Rails::Generators::Base
  include ActiveRecord::Generators::Migration
  include FusionRails::KeptMigrations

  source_root File.expand_path("templates", __dir__)

  def copy_outbound_email_model
    copy_file "models/outbound_email.rb", "app/models/outbound_email.rb"
  end

  def copy_email_logger_observer
    copy_file "observers/email_logger.rb", "app/observers/email_logger.rb"
  end

  def copy_show_view
    copy_file "views/outbound_emails/show.html.erb", "app/views/outbound_emails/show.html.erb"
  end

  def copy_tests
    copy_file "test/integration/outbound_emails_test.rb", "test/integration/outbound_emails_test.rb"
    copy_file "test/observers/email_logger_test.rb", "test/observers/email_logger_test.rb"
  end

  def inject_observer_into_application_config
    application_config = File.join(destination_root, "config/application.rb")
    return if File.read(application_config).include?("EmailLogger")

    inject_into_file "config/application.rb", after: "config.autoload_lib(ignore: %w[assets tasks])\n" do
      "\n    config.action_mailer.observers = %w[EmailLogger]\n"
    end
  end

  def inject_mailer_metadata_into_application_mailer
    application_mailer = File.join(destination_root, "app/mailers/application_mailer.rb")
    return if File.read(application_mailer).include?("tag_with_mailer_metadata")

    inject_into_file "app/mailers/application_mailer.rb", after: "layout \"mailer\"\n" do
      <<~RUBY

          after_action :tag_with_mailer_metadata

          private

          def tag_with_mailer_metadata
            headers["X-Mailer-Class"]  = self.class.name
            headers["X-Mailer-Action"] = action_name
          end
      RUBY
    end
  end

  def copy_migration
    migration_template "migration/create_outbound_emails.rb.erb", "db/migrate/create_outbound_emails.rb"
  end
end
