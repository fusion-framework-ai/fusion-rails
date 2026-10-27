class AddNamesToUsers < ActiveRecord::Migration[<%= ActiveRecord::Migration.current_version %>]
  def change
    # Nullable: a user from before names were asked for has none.
    add_column :users, :first_name, :string
    add_column :users, :last_name, :string
  end
end
