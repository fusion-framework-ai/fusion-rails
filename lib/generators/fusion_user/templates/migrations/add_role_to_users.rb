class AddRoleToUsers < ActiveRecord::Migration[<%= ActiveRecord::Migration.current_version %>]
  def change
    add_column :users, :role, :string, null: false, default: "member"
  end
end
