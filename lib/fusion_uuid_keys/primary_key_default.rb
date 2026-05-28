# frozen_string_literal: true

require "securerandom"

module FusionUuidKeys
  # Prepended onto ActiveRecord::Base's singleton class so that every model whose
  # primary key column is type :uuid automatically gets a user_default of
  # SecureRandom.uuid_v7 applied to its primary key attribute.
  #
  # Mirrors the mechanism Basecamp/37signals use in Fizzy, adapted for Postgres'
  # native uuid column type. The user_default fires through ActiveRecord's
  # attribute layer, so it covers .create / .save AND insert_all / upsert_all.
  # It does not cover raw connection.execute("INSERT …") — anything bypassing
  # AR entirely will still need to supply an id.
  #
  # When Postgres 18's native uuidv7() function is available app-wide, this
  # module can be retired in favour of a DB-side `default: -> { "uuidv7()" }`
  # on each uuid pk column.
  module PrimaryKeyDefault
    def load_schema!
      define_uuid_primary_key_pending_default
      super
    end

    private
      def define_uuid_primary_key_pending_default
        if uuid_primary_key?
          pending_attribute_modifications << PendingUuidDefault.new(primary_key)
        end
      rescue ActiveRecord::StatementInvalid
        # Table doesn't exist yet (pre-migrate boot, schema dump, etc.)
      end

      def uuid_primary_key?
        table_name &&
          primary_key &&
          schema_cache.columns_hash(table_name)[primary_key]&.type == :uuid
      end

      PendingUuidDefault = Struct.new(:name) do
        def apply_to(attribute_set)
          attribute_set[name] = attribute_set[name].with_user_default(-> { SecureRandom.uuid_v7 })
        end
      end
  end
end
