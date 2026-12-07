# frozen_string_literal: true

require "fusion_rails/solid_schemas"

# Fusion apps run the Solid trio in one database, a Postgres schema per connection
# (public + solid_queue + solid_cache + solid_cable). Those schemas must exist
# before db:prepare or db:migrate touches the Solid connections, and neither task
# creates them: prepare's fresh-database path loads db/schema.rb, which is scoped
# to public and so never contains them. Hooked as a prerequisite here, the schemas
# are in place before either task runs and the application never has to know.
db_namespace = namespace :db do
  desc "Create the Postgres schemas the Solid connections live in"
  task create_solid_schemas: :load_config do
    # Only the schemas this environment's connections name in schema_search_path:
    # only Postgres has schemas, and an app that gives each store its own database
    # (or SQLite's own file) has nothing to bootstrap.
    db_configs = ActiveRecord::Base.configurations.configs_for(env_name: Rails.env)

    databases = FusionRails::SolidSchemas.by_database(db_configs)

    databases.each do |db_config, schemas|
      ActiveRecord::Tasks::DatabaseTasks.create(db_config)
      ActiveRecord::Tasks::DatabaseTasks.with_temporary_connection(db_config) do |connection|
        schemas.each { |schema| connection.execute("CREATE SCHEMA IF NOT EXISTS #{schema}") }
      end
    end

    # Creating a database that already exists leaves the connection on Postgres's own
    # "postgres" database, where a task that follows in the same command finds no tables.
    ActiveRecord::Base.establish_connection(Rails.env.to_sym) if databases.any?
  end
end

%w[db:prepare db:migrate].each do |task|
  Rake::Task[task].enhance([db_namespace[:create_solid_schemas]])
end
