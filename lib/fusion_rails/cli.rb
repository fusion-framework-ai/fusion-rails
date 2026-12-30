# frozen_string_literal: true

module FusionRails
  class Error < StandardError; end

  class CLI
    REPOSITORY = "https://github.com/fusion-framework-ai/fusion-rails.git"

    BASE_OPTIONS = [
      "--database=postgresql",
      "--css=tailwind",
      "--force" # auto-overwrite on conflict instead of prompting
    ].freeze

    def initialize(app_name, skip_agent: false, mcp: false, skip_claude_rules: false, main: false)
      @app_name = app_name
      @skip_agent = skip_agent
      @mcp = mcp
      @skip_claude_rules = skip_claude_rules
      @main = main
    end

    def self.run(app_name, **options)
      new(app_name, **options).run
    end

    def run
      verify_rails!
      verify_postgres!
      verify_repository_access!
      generate_new_rails_app
    end

    private

    attr_reader :app_name, :skip_agent, :mcp, :skip_claude_rules, :main

    def verify_rails!
      unless system("which", "rails", out: File::NULL, err: File::NULL)
        raise Error, "Rails not found. Install with: gem install rails"
      end
    end

    def verify_postgres!
      unless system("pg_isready", out: File::NULL, err: File::NULL)
        raise Error, "PostgreSQL is not running. Try: brew services start postgresql@17"
      end
    end

    # With --main the generated app bundles the gems from GitHub. Checking that this
    # machine can reach the repository turns a bundle failure part-way through
    # generation into one sentence before anything is written.
    def verify_repository_access!
      return unless main
      return if ENV["FUSION_RAILS_PATH"]
      return if system("git", "ls-remote", "--heads", REPOSITORY, out: File::NULL, err: File::NULL)

      raise Error, "Cannot read #{REPOSITORY}. Check this machine's connection to GitHub."
    end

    def generate_new_rails_app
      template_path = File.expand_path("../templates/fusion.rb", __dir__)
      options = BASE_OPTIONS + ["-m=#{template_path}"]

      # The template reads these: one leaves fusion-agent out of the Gemfile, and
      # without the gem the installer skips the agent's install; one adds fusion-mcp,
      # and with the gem the installer runs its install; one skips the Claude
      # Code skills and usage rules; one takes the gems from main on GitHub.
      env = {}
      env["FUSION_SKIP_AGENT"] = "1" if skip_agent
      env["FUSION_MCP"] = "1" if mcp
      env["FUSION_SKIP_CLAUDE_RULES"] = "1" if skip_claude_rules
      env["FUSION_MAIN"] = "1" if main

      unless system(env, "rails", "new", app_name, *options)
        raise Error, "Failed to create Rails app"
      end
    end
  end
end
