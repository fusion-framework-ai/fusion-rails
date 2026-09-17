# frozen_string_literal: true

# Fusion apps run the Solid trio in one database, a Postgres schema per connection
# (public + solid_queue + solid_cache + solid_cable). Those schemas must exist
# before db:prepare or db:migrate touches the Solid connections, and neither task
# creates them: prepare's fresh-database path loads db/schema.rb, which is scoped
# to public and so never contains them. Hooked as a prerequisite here, the schemas
# are in place before either task runs and the application never has to know.
db_namespace = namespace :db do
  desc "Create the Postgres schemas the Solid connections live in"
  task create_solid_schemas: :load_config do
    primary = ActiveRecord::Base.configurations.configs_for(env_name: Rails.env, name: "primary")

    # Only apps on the schema-per-connection layout have anything to bootstrap, and
    # only Postgres has schemas: SQLite keeps each Solid store in its own file.
    if primary && primary.adapter == "postgresql"
      ActiveRecord::Tasks::DatabaseTasks.create(primary)
      ActiveRecord::Base.establish_connection(primary)
      %w[solid_queue solid_cache solid_cable].each do |schema|
        ActiveRecord::Base.connection.execute("CREATE SCHEMA IF NOT EXISTS #{schema}")
      end
    end
  end
end

%w[db:prepare db:migrate].each do |task|
  Rake::Task[task].enhance([db_namespace[:create_solid_schemas]])
end
