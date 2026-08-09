class CreateUserInvitations < ActiveRecord::Migration[<%= ActiveRecord::Migration.current_version %>]
  def change
    primary_key_type, foreign_key_type = primary_and_foreign_key_types

    create_table :user_invitations, id: primary_key_type do |t|
      t.string :email_address, null: false
      t.string :first_name, null: false
      t.string :last_name, null: false
      t.string :role, null: false
      t.string :token, null: false
      t.datetime :accepted_at
      t.references :user, foreign_key: true, type: foreign_key_type, index: { unique: true }

      t.timestamps
    end

    # has_secure_token retries on collision only when the database refuses the
    # duplicate, so the uniqueness has to live here.
    add_index :user_invitations, :token, unique: true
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
