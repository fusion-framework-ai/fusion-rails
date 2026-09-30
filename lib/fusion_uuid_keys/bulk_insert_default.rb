# frozen_string_literal: true

require "securerandom"

module FusionUuidKeys
  # insert_all, upsert_all and the singular insert and upsert, on the class and on a
  # relation, all build an InsertAll with the rows. So this is the one place that gives
  # a row of a uuid primary key an id when it has none. A row that carries an id keeps
  # it, and a table with another kind of key is left alone. Raw SQL through
  # connection.execute does not pass through here, and must carry its own id.
  module BulkInsertDefault
    def initialize(relation, connection, inserts, **options)
      model = relation.model
      key = model.primary_key

      if key && model.columns_hash[key]&.type == :uuid
        inserts = inserts.map do |row|
          row = row.stringify_keys
          row.key?(key) ? row : row.merge(key => SecureRandom.uuid_v7)
        end
      end

      super(relation, connection, inserts, **options)
    end
  end
end
