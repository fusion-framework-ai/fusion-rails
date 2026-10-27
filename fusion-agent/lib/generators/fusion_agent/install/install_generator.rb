# frozen_string_literal: true

require "rails/generators"
require "rails/generators/active_record"
require "generators/fusion_mention/fusion_mention_generator"
require "generators/fusion_skills/install/install_generator"
require "generators/ruby_llm/generator_helpers"

module FusionAgent
  # Installs the agent capability the way Active Storage installs its own: the
  # models never land in the app tree (they autoload from the gem), the migration
  # does — copied here and the app's thereafter, after a migration for RubyLLM's
  # own tables rendered from RubyLLM's template. Everything else is the app-side
  # surface a working agent layer needs: the fusion_agent initializer, the RubyLLM
  # config, the Tailwind safelist, and the skills.
  #
  # Front door: `bin/rails fusion_agent:install`.
  class InstallGenerator < Rails::Generators::Base
    include ActiveRecord::Generators::Migration
    include RubyLLM::Generators::GeneratorHelpers

    RUBY_LLM_TEMPLATES = File.join(Gem.loaded_specs["ruby_llm"].full_gem_path,
      "lib/generators/ruby_llm/install/templates")

    source_root File.expand_path("templates", __dir__)

    class_option :skip_claude_rules, type: :boolean, default: false,
      desc: "Install no Claude Code skills or usage rules"

    # Fusion::Agent::Message declares has_many_attached, so a turn dies
    # mid-generate without Active Storage's tables — found live, on a host that
    # had never needed them (PG::UndefinedTable, surfaced by the broken-turn UI
    # doing its job). The gem's test harness always knew; now the installer does.
    def install_active_storage
      return if Dir.glob(File.join(destination_root, "db/migrate/*active_storage*")).any?
      schema = File.join(destination_root, "db/schema.rb")
      return if File.exist?(schema) && File.read(schema).include?("active_storage_attachments")

      rails_command "active_storage:install"
    end

    # RubyLLM's own template, so the schema matches the installed version. Before
    # the agent tables, which reference the registry.
    def copy_ruby_llm_records_migration
      return if Dir.glob(File.join(destination_root, "db/migrate/*create_ruby_llm_records*")).any?

      migration_template File.join(RUBY_LLM_TEMPLATES, "create_ruby_llm_records_migration.rb.tt"),
        "db/migrate/create_ruby_llm_records.rb"
    end

    # Skipped when the app has it, --force or not: a migration already written may
    # already have run, and --force would write it again under a new timestamp.
    def copy_migration
      migration_template "migration/create_fusion_agent_tables.rb.tt",
        "db/migrate/create_fusion_agent_tables.rb", force: false, skip: true
    end

    # Chips are the default, not an option somebody wires: records the machinery
    # or the agent names render as clickable mention chips, and the initializer
    # below arrives with record_reference already pointing at Fusion::Mention::Token.
    def bring_mentions
      return if File.exist?(File.join(destination_root, "app/models/fusion/mention/token.rb"))

      invoke_sibling FusionMentionGenerator
    end

    def copy_initializers
      copy_file "initializers/fusion_agent.rb", "config/initializers/fusion_agent.rb"
      copy_file "initializers/ruby_llm.rb", "config/initializers/ruby_llm.rb"
    end

    # The app's agents inherit from it, as its jobs inherit from ApplicationJob.
    def copy_application_agent
      copy_file "agents/application_agent.rb", "app/agents/application_agent.rb", skip: true
    end

    def draw_routes
      routes = File.join(destination_root, "config/routes.rb")
      return if File.read(routes).include?("Fusion::Agent.draw_routes")

      inject_into_file "config/routes.rb", after: "Rails.application.routes.draw do\n" do
        %(  Fusion::Agent.draw_routes(self)\n\n)
      end
    end

    # RubyLLM checks that a provider key is configured before sending a request,
    # cassette replay included.
    def stub_test_keys
      helper = File.join(destination_root, "test/test_helper.rb")
      unless File.exist?(helper)
        say_status :skip, "test/test_helper.rb not found — stub RubyLLM keys wherever this app configures its tests", :yellow
        return
      end
      return if File.read(helper).include?("RubyLLM.config.anthropic_api_key")

      append_to_file "test/test_helper.rb", File.read(File.join(self.class.source_root, "test_keys.rb"))
    end

    def document_env_keys
      env = File.join(destination_root, ".env.example")
      unless File.exist?(env)
        say_status :skip, ".env.example not found — document ANTHROPIC_API_KEY (and friends) wherever this app keeps its keys", :yellow
        return
      end
      return if File.read(env).include?("ANTHROPIC_API_KEY")

      append_to_file ".env.example", File.read(File.join(self.class.source_root, "env.example"))
    end

    # Tailwind finds classes by scanning source files, and this gem's views are not
    # in the application tree. The safelist is those views concatenated, never
    # rendered — built in the gem's repository, so after a gem update the app runs
    # this installer again to take the new copy.
    def copy_safelist
      copy_file "fusion-agent.html", "app/views/layouts/fusion-agent.safelist.html"
    end

    def add_stylesheet
      css = File.join(destination_root, "app/assets/tailwind/application.css")
      unless File.exist?(css)
        say_status :skip, "app/assets/tailwind/application.css not found", :yellow
        return
      end
      return if File.read(css).include?("working-pulse")

      append_to_file "app/assets/tailwind/application.css",
        File.read(File.join(self.class.source_root, "tailwind.css"))
    end

    def install_skills
      invoke_sibling FusionSkills::InstallGenerator, force: true unless options[:skip_claude_rules]
    end

    def report
      say_status :next, "run bin/rails db:migrate, set ANTHROPIC_API_KEY, " \
        "then bin/rails generate fusion_agent:session_chat <resources> for a user chat", :green
    end

    private
      # The sibling generators this one leans on are file copiers, so they run in
      # this process through Thor's invoke — the parent's shell, options (--pretend,
      # --skip, --quiet) and destination reach them, and no Rails application is
      # needed, which is what lets the whole install run under a generator test.
      # `generate` shelled out to bin/rails instead, and aborted the install when
      # the shell-out failed. A real install only: neither sibling is built to be
      # revoked (the skills installer's revoke would take every gem's skills with
      # it), the skills installer writes its manifest outside Thor's actions so
      # --pretend would not hold it back, and `generate` reached them in neither
      # case either.
      def invoke_sibling(generator, **extra)
        return unless behavior == :invoke && !options[:pretend]

        # Thor takes the hash it is given in place of the parent's options, so the
        # parent's are merged in by hand for --skip and --quiet to carry through.
        invoke generator, [], options.to_h.merge(extra)
      end
  end
end
