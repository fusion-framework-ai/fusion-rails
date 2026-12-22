class CreateSessionAccessTokens < ActiveRecord::Migration[<%= ActiveRecord::Migration.current_version %>]
  def change
    primary_key_type, foreign_key_type = primary_and_foreign_key_types

    create_table :session_access_tokens, id: primary_key_type do |t|
      # The database deletes these too, so a job that clears old sessions with delete_all
      # still can.
      t.references :session, null: false, foreign_key: { on_delete: :cascade }, type: foreign_key_type
      t.string :companion_service_name, null: false
      t.string :code_digest
      t.string :code_challenge
      t.string :token_digest
      t.datetime :expires_at, null: false

      t.timestamps
    end

    add_index :session_access_tokens, :code_digest, unique: true
    add_index :session_access_tokens, :token_digest, unique: true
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
