# frozen_string_literal: true

require "rails/generators"
require "rails/generators/active_record"

module FusionAgent
  # Adds the tables an MCP client's OAuth sign-in is kept in. Everything else about
  # the sign-in ships in the gem, so the migration is all an application takes.
  #
  # Front door: `bin/rails fusion_agent:oauth`.
  class OauthGenerator < Rails::Generators::Base
    include ActiveRecord::Generators::Migration

    source_root File.expand_path("templates", __dir__)

    # Skipped when the application has it: a migration already written may already have run.
    def copy_migration
      migration_template "migration/create_oauth_tables.rb.tt", "db/migrate/create_oauth_tables.rb",
        force: false, skip: true
    end

    def report
      say_status :next, "run bin/rails db:migrate, then declare offers_record_tools_over_mcp to: " \
        "and the roles that may connect, in each agent that offers its tools", :green
    end
  end
end
