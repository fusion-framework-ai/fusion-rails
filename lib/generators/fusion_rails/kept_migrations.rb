# frozen_string_literal: true

module FusionRails
  # A migration the app already has may already have run. Rails' --force removes it
  # and writes the gem's current version under a new timestamp, which db:migrate then
  # runs against the tables the first one made. So a migration of the same name is
  # kept, --force or not, the way `railties:install:migrations` skips one; a change
  # to a table ships as a migration of its own.
  #
  # Include it after the Rails migration module, so its migration_template comes first.
  module KeptMigrations
    def migration_template(source, destination, config = {})
      super(source, destination, config.merge(force: false, skip: true))
    end
  end
end
