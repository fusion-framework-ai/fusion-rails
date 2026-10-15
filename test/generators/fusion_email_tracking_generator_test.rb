# frozen_string_literal: true

require "test_helper"
# The generator stamps a migration, so this file needs the constant the rest of the
# suite deliberately runs without.
require "active_record"
require "rails/generators"
require "rails/generators/testing/behavior"
require "rails/generators/testing/assertions"
require "generators/fusion_email_tracking/fusion_email_tracking_generator"

class FusionEmailTrackingGeneratorTest < Rails::Generators::TestCase
  tests FusionEmailTrackingGenerator
  destination File.expand_path("../tmp", __dir__)

  setup do
    prepare_destination
    write "config/application.rb", "module App\n  class Application < Rails::Application\n    config.autoload_lib(ignore: %w[assets tasks])\n  end\nend\n"
    write "app/mailers/application_mailer.rb", "class ApplicationMailer < ActionMailer::Base\n  layout \"mailer\"\nend\n"
  end

  test "copies the admin-only model, the observer, the page, the tests and a migration" do
    run_generator

    assert_file "app/models/outbound_email.rb", /policy visible_to: :admin/
    assert_file "app/observers/email_logger.rb", /def self\.delivered_email/
    assert_file "app/views/outbound_emails/show.html.erb"
    assert_file "test/integration/outbound_emails_test.rb"
    assert_file "test/observers/email_logger_test.rb"
    assert_migration "db/migrate/create_outbound_emails.rb", /create_table :outbound_emails/
  end

  test "registers the observer and tags each email with its mailer, once however often it runs" do
    2.times { run_generator }

    assert_file "config/application.rb" do |application|
      assert_equal 1, application.scan("config.action_mailer.observers = %w[EmailLogger]").size
    end
    assert_file "app/mailers/application_mailer.rb" do |mailer|
      assert_equal 1, mailer.scan("after_action :tag_with_mailer_metadata").size
    end
  end

  test "joins the callback and private method fusion_user gave the mailer" do
    write "app/mailers/application_mailer.rb", <<~RUBY
      class ApplicationMailer < ActionMailer::Base
        default from: ENV["MAILER_FROM_ADDRESS"]
        layout "mailer"

        before_action :attach_logo

        private

          def attach_logo
            attachments.inline["logo.png"] = File.read(FusionRails.logo_raster)
          end
      end
    RUBY

    run_generator

    assert_file "app/mailers/application_mailer.rb", <<~RUBY
      class ApplicationMailer < ActionMailer::Base
        default from: ENV["MAILER_FROM_ADDRESS"]
        layout "mailer"

        before_action :attach_logo
        after_action :tag_with_mailer_metadata

        private

          def attach_logo
            attachments.inline["logo.png"] = File.read(FusionRails.logo_raster)
          end

          def tag_with_mailer_metadata
            headers["X-Mailer-Class"]  = self.class.name
            headers["X-Mailer-Action"] = action_name
          end
      end
    RUBY
  end

  test "gives a mailer with no private section an indented one" do
    run_generator

    assert_file "app/mailers/application_mailer.rb", <<~RUBY
      class ApplicationMailer < ActionMailer::Base
        layout "mailer"

        after_action :tag_with_mailer_metadata

        private

          def tag_with_mailer_metadata
            headers["X-Mailer-Class"]  = self.class.name
            headers["X-Mailer-Action"] = action_name
          end
      end
    RUBY
  end

  private
    def write(path, content)
      full = File.join(destination_root, path)
      FileUtils.mkdir_p(File.dirname(full))
      File.write(full, content)
    end
end
