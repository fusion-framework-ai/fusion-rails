class CreateUserAccessTokens < ActiveRecord::Migration[<%= ActiveRecord::Migration.current_version %>]
  def change
    primary_key_type, foreign_key_type = primary_and_foreign_key_types

    create_table :user_access_tokens, id: primary_key_type do |t|
      t.references :user, null: false, foreign_key: true, type: foreign_key_type
      t.string :name, null: false
      t.string :permission, null: false, default: "read"
      t.string :token, null: false

      t.timestamps
    end

    # has_secure_token retries on collision only when the database refuses the
    # duplicate, so the uniqueness has to live here.
    add_index :user_access_tokens, :token, unique: true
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
