# frozen_string_literal: true

module FusionRails
  # One railtie wires the gem's whole app/ tree into the host. It replaces the
  # separate railtie fusion-auto-controller carried as a standalone gem.
  #
  # A Railtie rather than an Engine: the gem's controllers and views sit in the
  # host's own namespace and are overridable by it, not mounted behind a point.
  class Railtie < Rails::Railtie
    GEM_ROOT = File.expand_path("../..", __dir__)
    APP_PATH = File.join(GEM_ROOT, "app")

    # Settings hang off Rails' own config object, so an application sets them in an
    # initializer without naming a constant of ours, which Zeitwerk cannot resolve yet.
    #
    # How people get in (the fusion_user generator): open sign-up, Sign in with Google,
    # and the email domains an account may be created for (empty allows any).
    config.fusion_user = ActiveSupport::OrderedOptions.new
    config.fusion_user.enable_direct_sign_up = true
    config.fusion_user.enable_google_sign_in = true
    config.fusion_user.allowed_sign_up_email_domains = []
    # The servers that sign a user in through the application (the
    # fusion_companion_service generator).
    config.fusion_user.companion_services = {}

    # The largest file a comment may carry (the fusion_comment generator).
    config.fusion_comment = ActiveSupport::OrderedOptions.new
    config.fusion_comment.max_attachment_size = 25 * 1024 * 1024

    initializer "fusion_rails.deprecator" do |app|
      app.deprecators[:fusion_rails] = FusionRails.deprecator
    end

    # The JSON:API media type, answered by a model that declares api: :jsonapi, and
    # its documents read into params as JSON is.
    initializer "fusion_rails.jsonapi_media_type" do
      Mime::Type.register "application/vnd.api+json", :jsonapi unless Mime[:jsonapi]
      ActionDispatch::Request.parameter_parsers[:jsonapi] = ->(body) { ActiveSupport::JSON.decode(body).then { it.is_a?(Hash) ? it : { "_json" => it } } }
    end

    # google_sign_in filters Google's code parameter as :code, and a symbol filter
    # matches any name that contains it. The auto views leave a filtered column out,
    # so a column such as postal_code was missing from every page and form.
    initializer "fusion_rails.filter_only_the_code_parameter", after: "google_sign_in.parameter_filters" do |app|
      app.config.filter_parameters.map! { |filter| filter == :code ? /\Acode\z/ : filter }
    end

    # A companion service proves with it that a sign-in is its own, and no name Rails
    # filters matches it.
    initializer "fusion_rails.filter_the_code_verifier" do |app|
      app.config.filter_parameters += [ :code_verifier ]
    end

    initializer "fusion_rails.sensitive_attributes" do
      ActiveSupport.on_load(:active_record) { include FusionRails::SensitiveAttributes }
    end

    initializer "fusion_rails.autoload_paths", before: :set_autoload_paths do |app|
      %w[controllers models models/concerns helpers].each do |subdir|
        app.config.autoload_paths << File.join(APP_PATH, subdir)
      end
    end

    # Appended, not prepended: an application that puts its own file at the same
    # logical path — its own navbar, its own index — wins over the gem's.
    initializer "fusion_rails.view_paths" do
      ActiveSupport.on_load(:action_controller_base) do
        append_view_path File.join(APP_PATH, "views")
      end
    end

    initializer "fusion_rails.helpers" do
      ActiveSupport.on_load(:action_controller_base) do
        helper AutoHelper
        helper AutoComponentsHelper
        helper AutoJsonApiHelper
        helper HeroiconsHelper
        # Auto::TableCell delegates status_color to the view for every enum column, so
        # a table with an enum column in it raises without this one.
        helper FusionHelper
      end

      ActiveSupport.on_load(:action_mailer) do
        helper MailThemeHelper
      end
    end

    # Eager-load models so has_auto_controller macros run before routes are drawn.
    # Guarded: a host without app/models (a bare harness, a stripped-down app) must
    # boot rather than trip Zeitwerk on a directory that isn't there.
    # A dataset that gives away too much stops the application here, not its first reader.
    initializer "fusion_rails.to_prepare" do |app|
      app.config.to_prepare do
        [ Rails.root.join("app/models"), Rails.root.join("app/datasets") ].each do |folder|
          Rails.autoloaders.main.eager_load_dir(folder) if Dir.exist?(folder)
        end
        FusionRails::Dataset.descendants.each(&:verify!)
      end
    end

    initializer "fusion_rails.assets" do |app|
      app.config.assets.paths << File.join(APP_PATH, "javascript")
      app.config.assets.paths << File.join(APP_PATH, "assets", "images")
    end

    # Merged before importmap-rails builds the map, so the gem's Stimulus
    # controllers are pinned under the same "controllers" namespace the host's
    # eagerLoadControllersFrom already walks. Nothing is needed in the host.
    initializer "fusion_rails.importmap", before: "importmap" do |app|
      app.config.importmap.paths << File.join(GEM_ROOT, "config", "importmap.rb")
    end

    initializer "fusion_rails.create_schema_if_not_exists" do
      ActiveSupport.on_load(:active_record_postgresqladapter) do
        require "fusion_rails/create_schema_if_not_exists"
        ActiveRecord::ConnectionAdapters::PostgreSQLAdapter.prepend(
          FusionRails::CreateSchemaIfNotExists
        )
      end
    end

    rake_tasks do
      load File.join(GEM_ROOT, "lib", "tasks", "fusion_logo.rake")
      load File.join(GEM_ROOT, "lib", "tasks", "fusion_solid_schemas.rake")
      load File.join(GEM_ROOT, "lib", "tasks", "fusion.rake")
      load File.join(GEM_ROOT, "lib", "tasks", "fusion_skills.rake")
      load File.join(GEM_ROOT, "lib", "tasks", "fusion_policy.rake")
      load File.join(GEM_ROOT, "lib", "tasks", "fusion_change.rake")
      load File.join(GEM_ROOT, "lib", "tasks", "fusion_esbuild.rake")
    end

    # Said once at boot, in development only: `bundle update` moves the gems' skills
    # and usage rules and leaves the installed copies where they were. One warning
    # covers every registered gem.
    config.after_initialize do
      FusionSkills.warn_if_installed_skills_are_behind(Rails.root) if Rails.env.development?
    end
  end
end
