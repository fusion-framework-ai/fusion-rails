class CreateUserOauths < ActiveRecord::Migration[<%= ActiveRecord::Migration.current_version %>]
  def change
    primary_key_type, foreign_key_type = primary_and_foreign_key_types

    create_table :user_oauths, id: primary_key_type do |t|
      t.references :user, null: false, foreign_key: true, type: foreign_key_type
      t.references :access_token, foreign_key: { to_table: :user_access_tokens }, type: foreign_key_type
      t.string :client_id, null: false
      t.string :client_name, null: false
      t.string :redirect_uri, null: false
      t.string :code_challenge, null: false
      t.string :permission, null: false, default: "read"
      t.string :code

      t.timestamps
    end

    add_index :user_oauths, :code, unique: true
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
