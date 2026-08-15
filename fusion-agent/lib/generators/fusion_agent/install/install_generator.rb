# frozen_string_literal: true

require "rails/generators"
require "rails/generators/active_record"

module FusionAgent
  # Installs the agent capability the way Active Storage installs its own: the
  # models never land in the app tree (they autoload from the gem), the migration
  # does — copied here and the app's thereafter. Everything else is the app-side
  # surface a working agent layer needs: the seams initializer, the RubyLLM
  # config, the model roster, the Tailwind safelist, and the skills.
  #
  # Front door: `bin/rails fusion_agent:install`.
  class InstallGenerator < Rails::Generators::Base
    include ActiveRecord::Generators::Migration

    source_root File.expand_path("templates", __dir__)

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

    def copy_migration
      migration_template "migration/create_fusion_agent_tables.rb.erb",
        "db/migrate/create_fusion_agent_tables.rb"
    end

    # Chips are the default, not an option somebody wires: records the machinery
    # or the agent names render as clickable mention chips, and the initializer
    # below arrives with the seams already pointing at Fusion::Mention::Token.
    def bring_mentions
      return if File.exist?(File.join(destination_root, "app/models/fusion/mention/token.rb"))

      generate "fusion_mention"
    end

    def copy_initializers
      copy_file "initializers/fusion_agent.rb", "config/initializers/fusion_agent.rb"
      copy_file "initializers/ruby_llm.rb", "config/initializers/ruby_llm.rb"
    end

    def draw_routes
      routes = File.join(destination_root, "config/routes.rb")
      return if File.read(routes).include?("Fusion::Agent.draw_routes")

      inject_into_file "config/routes.rb", after: "Rails.application.routes.draw do\n" do
        %(  Fusion::Agent.draw_routes(self)\n\n)
      end
    end

    def seed_model_roster
      seeds = File.join(destination_root, "db/seeds.rb")
      if File.exist?(seeds)
        return if File.read(seeds).include?("Fusion::Agent::LlmModel")
        append_to_file "db/seeds.rb", File.read(File.join(self.class.source_root, "seeds.rb"))
      else
        copy_file "seeds.rb", "db/seeds.rb"
      end
    end

    def copy_model_fixture
      copy_file "fixtures/llm_models.yml", "test/fixtures/fusion/agent/llm_models.yml"
    end

    # The suite's counterpart of the env keys: opening a conversation stamps a
    # model, and RubyLLM checks a key exists before resolving one — without this,
    # the first test that touches a conversation fails on missing credentials.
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
    # rendered — rebuild with `bin/rails fusion_agent:safelist` after a gem update.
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
      generate "fusion_skills:install", "--force"
    end

    def report
      say_status :next, "run bin/rails db:migrate && bin/rails db:seed, set ANTHROPIC_API_KEY, " \
        "then bin/rails generate fusion_agent:session_chat <resources> for a user chat", :green
    end
  end
end
