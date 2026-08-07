# frozen_string_literal: true

module FusionRails
  # A scoped schema dump opens with `create_schema "solid_cable"`, and fusion-rails
  # has already created that schema ahead of db:prepare / db:migrate — so loading
  # the dump into a bootstrapped database raises PG::DuplicateSchema. Postgres has
  # the tolerant form; make it the default.
  module CreateSchemaIfNotExists
    def create_schema(schema_name, **options)
      super(schema_name, **{ if_not_exists: true }.merge(options))
    end
  end
end
