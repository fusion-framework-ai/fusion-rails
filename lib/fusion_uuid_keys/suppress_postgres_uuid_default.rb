# frozen_string_literal: true

module FusionUuidKeys
  # Prepended onto ActiveRecord::ConnectionAdapters::PostgreSQL::ColumnMethods
  # to suppress Rails' auto-attached `gen_random_uuid()` default on every
  # `:uuid` primary key column.
  #
  # Patch point (Rails 8.1.3):
  #   activerecord-8.1.3/lib/active_record/connection_adapters/postgresql/
  #     schema_definitions.rb:37-43
  #
  #     def primary_key(name, type = :primary_key, **options)
  #       if type == :uuid
  #         options[:default] = options.fetch(:default, "gen_random_uuid()")
  #       end
  #       super
  #     end
  #
  # The escape hatch — passing `default: nil` — is documented at L21-28 of the
  # same file. We use it: when a caller declares `id: :uuid` without supplying
  # an explicit default, we force `options[:default] = nil` before super sees
  # the call, so the original code's `options.fetch(:default, …)` returns nil
  # and no default is attached.
  #
  # Effect: bulk INSERT paths that bypass ActiveRecord's attribute layer
  # (insert_all / upsert_all / raw SQL) without supplying an `id` now fail
  # loudly with a NOT NULL violation, instead of silently falling through to a
  # DB-generated UUIDv4. This avoids the mixed v4/v7 contamination that the
  # auto-default would otherwise allow on Postgres.
  #
  # Callers who explicitly want a DB default (e.g. on Postgres 18 with
  # `default: -> { "uuidv7()" }`, or on older PG with gen_random_uuid()
  # accepted) can pass it through `create_table :foo, id: :uuid, default: …`
  # and this module leaves it alone.
  module SuppressPostgresUuidDefault
    def primary_key(name, type = :primary_key, **options)
      if type == :uuid && !options.key?(:default)
        options[:default] = nil
      end
      super
    end
  end
end
