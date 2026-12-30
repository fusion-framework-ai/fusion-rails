# frozen_string_literal: true

require "rails/generators"
require "rails/generators/active_record"
require "generators/fusion_skills/install/install_generator"

module FusionMcp
  # Adds what an application takes to serve its models over MCP: the tables an MCP
  # client's OAuth sign-in is kept in, and the routes. The server, the sign-in pages
  # and Doorkeeper's configuration stay in the gem.
  #
  # Front door: `bin/rails fusion_mcp:install`.
  class InstallGenerator < Rails::Generators::Base
    include ActiveRecord::Generators::Migration

    source_root File.expand_path("templates", __dir__)

    class_option :skip_claude_rules, type: :boolean, default: false,
      desc: "Leave the rules for Claude Code out of .claude/rules"

    # Skipped when the application has it: a migration already written may already have run.
    def copy_migration
      migration_template "migration/create_oauth_tables.rb.tt", "db/migrate/create_oauth_tables.rb",
        force: false, skip: true
    end

    # Before the auto controllers' routes, so no model's pages can take the address.
    def draw_routes
      routes = File.join(destination_root, "config/routes.rb")
      return unless File.exist?(routes)
      return if File.read(routes).include?("Fusion::Mcp.draw_routes")

      inject_into_file "config/routes.rb", after: "Rails.application.routes.draw do\n" do
        %(  Fusion::Mcp.draw_routes(self)\n\n)
      end
    end

    # Tailwind finds classes by scanning source files, and this gem's views are not in
    # the application tree. The safelist is those views concatenated, never rendered.
    def copy_safelist
      copy_file "fusion-mcp.html", "app/views/layouts/fusion-mcp.safelist.html"
    end

    # As fusion_agent:install runs it: not under --pretend or a revoke, and with this
    # generator's own options carried through.
    def install_skills
      return if options[:skip_claude_rules] || behavior != :invoke || options[:pretend]

      invoke FusionSkills::InstallGenerator, [], options.to_h.merge(force: true)
    end

    def report
      say_status :next, "run bin/rails db:migrate, then declare mcp: on each model to offer, " \
        "such as has_auto_controller mcp: :read_only", :green
    end
  end
end
