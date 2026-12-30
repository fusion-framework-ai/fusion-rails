# frozen_string_literal: true

require "rails/generators"

module FusionRails
  # Runs every capability generator in the one order that works. The ordering
  # knowledge lived as comments in the predecessor CLI fusion-works' app template when each capability
  # was its own gem; now the platform owns it, and an app — new or existing —
  # installs the whole stack with `bin/rails g fusion_rails:install`.
  #
  # Each sub-generator gets --force: they spawn fresh generator runs that do not
  # inherit the --force passed to `rails new`, so without it they prompt on
  # conflicts (e.g. overwriting app/views/layouts/mailer.html.erb). A migration the
  # app already has is kept regardless (FusionRails::KeptMigrations).
  class InstallGenerator < Rails::Generators::Base
    # Apps inform the platform — skill improvements are upstreamed into this gem —
    # so the gem's copy is canonical and overwriting the installed skills is the
    # default. --no-force-skills is for the one moment that isn't true: an app
    # holding local skill edits not yet upstreamed, where the installers' drift
    # protection should refuse and name the files instead of steamrolling them.
    class_option :force_skills, type: :boolean, default: true,
      desc: "Overwrite the installed .claude/rules and .claude/skills with the gems' copies"

    # For an app that doesn't want Fusion's Claude Code skills and usage rules:
    # `fusion new APP_NAME --skip-claude-rules`.
    class_option :skip_claude_rules, type: :boolean, default: false,
      desc: "Install no Claude Code skills or usage rules"

    source_root File.expand_path("templates", __dir__)

    def install
      # Encryption keys from the environment, before any capability that encrypts a
      # column (fusion_user's passcode) or logs one (fusion_change).
      copy_file "config/initializers/active_record_encryption.rb", "config/initializers/active_record_encryption.rb"

      # First: later generators build on its layouts, icon helper, theme
      # controller, and daisyUI theme, and it injects AutoControllable into
      # ApplicationRecord.
      generate "auto_controller", "--force"

      generate "fusion_change", "--force"

      generate "money", "--force"
      generate "fusion_user", "--force"

      # After fusion_user: builds on the User it installs — the role enum its policy
      # resolves against, the Authentication concern, the auth layout.
      generate "fusion_user_invitation", "--force"

      # After fusion_user too: hangs access tokens off that User and patches the
      # Authentication concern and Current that generator leaves alone, so a bearer
      # token signs a JSON request in.
      generate "fusion_user_access_token", "--force"

      generate "fusion_email_tracking", "--force"

      # Last of the capability generators: the generated Comment ships with its
      # has_nested_auto_controllers line commented out, so it boots before any
      # parent models exist.
      generate "fusion_comment", "--force"

      # Self-contained — it brings its own sign-in helper — but kept after fusion_user
      # so the sign-in page that helper drives exists by the time anyone runs a test.
      generate "fusion_system_tests:install", "--force"

      generate "fusion_skills:install", *skills_force unless options[:skip_claude_rules]

      # The agent layer is its own gem in this repository; an app that bundles it
      # gets its install here too (last: its session-chat surface builds on the
      # layouts, User, sessions controller and routes everything above put in place).
      # The railtie, not the bare module: bundler evaluates every gemspec it finds
      # in a path or git source, and the gemspec's require_relative defines
      # FusionAgent::VERSION even in apps that never bundle the gem.
      generate "fusion_agent:install", "--force", *("--skip-claude-rules" if options[:skip_claude_rules]) if defined?(FusionAgent::Railtie)

      # So is MCP, which an app bundles when it offers its models to an MCP client.
      generate "fusion_mcp:install", "--force", *("--skip-claude-rules" if options[:skip_claude_rules]) if defined?(FusionMcp::Railtie)
    end

    private
      def skills_force = options[:force_skills] ? [ "--force" ] : []
  end
end
