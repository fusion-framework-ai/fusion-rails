# frozen_string_literal: true

require "rails/railtie"

module FusionUuidKeys
  class Railtie < ::Rails::Railtie
    # Make every `rails g model` / `rails g migration` and every Fusion-gem
    # migration template (all of which read this setting) default to
    # uuid primary keys and uuid foreign keys.
    config.app_generators.orm :active_record, primary_key_type: :uuid

    # Install the per-attribute UUIDv7 user_default for any uuid primary key.
    # Fires for Model.create / Model.save / Model.new.save through
    # ActiveRecord's attribute layer.
    initializer "fusion_uuid_keys.install_primary_key_default" do
      ActiveSupport.on_load(:active_record) do
        ActiveRecord::Base.singleton_class.prepend(FusionUuidKeys::PrimaryKeyDefault)
      end
    end

    # Suppress Rails' auto-attached gen_random_uuid() default on every :uuid
    # primary key column. Any path that bypasses ActiveRecord's attribute
    # layer (insert_all / upsert_all / raw SQL) must now supply an explicit
    # id; the column is NOT NULL with no DB default, so omitting id raises
    # rather than silently producing a UUIDv4.
    # SQLite gets a uuid type of its own, so an app runs on either database with
    # the same ids (see sqlite_uuid.rb).
    initializer "fusion_uuid_keys.sqlite_uuid" do
      ActiveSupport.on_load(:active_record_sqlite3adapter) do
        require "fusion_uuid_keys/sqlite_uuid"
        FusionUuidKeys::SqliteUuid.install
      end
    end

    initializer "fusion_uuid_keys.suppress_postgres_uuid_default" do
      ActiveSupport.on_load(:active_record_postgresqladapter) do
        ActiveRecord::ConnectionAdapters::PostgreSQL::ColumnMethods.prepend(
          FusionUuidKeys::SuppressPostgresUuidDefault
        )
      end
    end
  end
end
