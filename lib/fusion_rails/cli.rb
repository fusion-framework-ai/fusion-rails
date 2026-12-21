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

    def initialize(app_name, skip_agent: false, skip_claude_rules: false)
      @app_name = app_name
      @skip_agent = skip_agent
      @skip_claude_rules = skip_claude_rules
    end

    def self.run(app_name, skip_agent: false, skip_claude_rules: false)
      new(app_name, skip_agent: skip_agent, skip_claude_rules: skip_claude_rules).run
    end

    def run
      verify_rails!
      verify_postgres!
      verify_repository_access!
      generate_new_rails_app
    end

    private

    attr_reader :app_name, :skip_agent, :skip_claude_rules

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

    # The generated app bundles fusion-rails from a private GitHub repository. Checking
    # that this machine can read it turns a bundle failure part-way through generation
    # into one sentence before anything is written.
    def verify_repository_access!
      return if ENV["FUSION_RAILS_PATH"]
      return if system("git", "ls-remote", "--heads", REPOSITORY, out: File::NULL, err: File::NULL)

      raise Error, "Cannot read #{REPOSITORY}. Sign in to GitHub with `gh auth login`, " \
                   "with an account that has access to the repository."
    end

    def generate_new_rails_app
      template_path = File.expand_path("../templates/fusion.rb", __dir__)
      options = BASE_OPTIONS + ["-m=#{template_path}"]

      # The template reads these: one leaves fusion-agent out of the Gemfile, and
      # without the gem the installer skips the agent's install; the other skips the
      # Claude Code skills and usage rules.
      env = {}
      env["FUSION_SKIP_AGENT"] = "1" if skip_agent
      env["FUSION_SKIP_CLAUDE_RULES"] = "1" if skip_claude_rules

      unless system(env, "rails", "new", app_name, *options)
        raise Error, "Failed to create Rails app"
      end
    end
  end
end
