class CreateUserOneTimePasscodes < ActiveRecord::Migration[<%= ActiveRecord::Migration.current_version %>]
  def change
    primary_key_type, foreign_key_type = primary_and_foreign_key_types

    create_table :user_one_time_passcodes, id: primary_key_type do |t|
      # A sign-up's passcode has no user yet, only the address it was sent to.
      t.references :user, foreign_key: true, type: foreign_key_type
      t.string :email_address
      t.string :uuid, null: false
      t.string :code, null: false
      t.datetime :used_at
      t.datetime :expires_at, null: false
      t.integer :attempts, default: 0, null: false
      t.timestamps
    end

    add_index :user_one_time_passcodes, :uuid, unique: true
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
