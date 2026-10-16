class AddDeactivatedAtToUsers < ActiveRecord::Migration[<%= ActiveRecord::Migration.current_version %>]
  def change
    add_column :users, :deactivated_at, :datetime

    # An address is unique among active users only: a deactivated user keeps theirs,
    # and the same address can sign up again as a new user.
    remove_index :users, :email_address, unique: true
    add_index :users, :email_address, unique: true, where: "deactivated_at IS NULL"
  end
end
