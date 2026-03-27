class CreateOneTimePasscodes < ActiveRecord::Migration[<%= ActiveRecord::Migration.current_version %>]
  def change
    create_table :one_time_passcodes do |t|
      t.references :user, null: false, foreign_key: true
      t.string :uuid, null: false
      t.string :code, null: false
      t.datetime :used_at
      t.datetime :expires_at, null: false
      t.integer :attempts, default: 0, null: false
      t.timestamps
    end

    add_index :one_time_passcodes, :uuid, unique: true
  end
end
