class CreateDatasetReads < ActiveRecord::Migration[<%= ActiveRecord::Migration.current_version %>]
  def change
    primary_key_type, foreign_key_type = primary_and_foreign_key_types

    create_table :dataset_reads, id: primary_key_type do |t|
      t.string :dataset_name, null: false
      # The record of a read outlives its reader, as a change does its author.
      t.references :user, foreign_key: { on_delete: :nullify }, type: foreign_key_type
      t.string :companion_service_name, null: false
      t.string :report
      t.integer :records_count

      t.timestamps
    end
  end

  private
    def primary_and_foreign_key_types
      config = Rails.configuration.generators
      setting = config.options[config.orm][:primary_key_type]
      primary_key_type = setting || :primary_key
      foreign_key_type = setting || :bigint
      [ primary_key_type, foreign_key_type ]
    end
end
