# frozen_string_literal: true

module FusionUuidKeys
  # UUID primary keys on SQLite, the way Fizzy does it: SQLite has no uuid type, so
  # the gem teaches the adapter one. A column declared `uuid` stores the 36-character
  # hyphenated form as text, reads back as type :uuid so PrimaryKeyDefault mints the
  # id and the schema dumper writes `t.uuid`, and casts the way Postgres' uuid does —
  # a malformed value becomes nil rather than a string that matches nothing.
  module SqliteUuid
    SQL_TYPE = "uuid"
    FORMAT = /\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/

    class Type < ActiveModel::Type::String
      def type = :uuid

      private
        def cast_value(value)
          value = value.to_s.downcase
          value if value.match?(FORMAT)
        end
    end

    # The adapter: `uuid` is a native type (so `type_to_sql` emits it and the dumper
    # accepts it) and a column declared that way looks up to the uuid type.
    module Adapter
      def lookup_cast_type(sql_type)
        sql_type == SQL_TYPE ? Type.new : super
      end
    end

    module NativeTypes
      def native_database_types
        @native_database_types_with_uuid ||= super.merge(uuid: { name: SQL_TYPE })
      end
    end

    # `t.uuid` on every adapter's table definition; Postgres already has it.
    module ColumnMethod
      def uuid(name, **options)
        column(name, :uuid, **options)
      end
    end

    def self.install
      ActiveRecord::Type.register(:uuid, Type, adapter: :sqlite3)
      ActiveRecord::ConnectionAdapters::TableDefinition.prepend(ColumnMethod)
      ActiveRecord::ConnectionAdapters::SQLite3Adapter.prepend(Adapter)
      ActiveRecord::ConnectionAdapters::SQLite3Adapter.singleton_class.prepend(NativeTypes)
    end
  end
end
