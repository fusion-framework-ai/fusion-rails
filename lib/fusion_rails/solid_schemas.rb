# frozen_string_literal: true

module FusionRails
  # Which Postgres schemas db:create_solid_schemas creates, and in which database. A
  # Solid store's schema is created only where a connection's schema_search_path names
  # it: an environment that runs a store elsewhere, or not at all, gets no empty schema
  # for it, and an app that gives each store its own database gets none.
  module SolidSchemas
    NAMES = %w[ solid_queue solid_cache solid_cable ].freeze

    # { a configuration of the database => the schemas to create in it }
    def self.by_database(db_configs)
      db_configs
        .select { |db_config| db_config.adapter == "postgresql" }
        .group_by(&:database)
        .filter_map do |_, configs|
          schemas = configs.flat_map { |db_config| named_in(db_config) }.uniq
          [ configs.first, schemas ] if schemas.any?
        end
        .to_h
    end

    def self.named_in(db_config)
      db_config.configuration_hash[:schema_search_path].to_s.split(",").map(&:strip) & NAMES
    end
    private_class_method :named_in
  end
end
