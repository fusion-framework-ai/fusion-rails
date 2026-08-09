class UniqueUserOnUserInvitations < ActiveRecord::Migration[<%= ActiveRecord::Migration.current_version %>]
  def change
    # Only accept writes user_id, and it refuses an address that already has an account,
    # so a user can never be the outcome of two invitations. Said here rather than left
    # to the code that happens to be true today. Postgres allows many nulls in a unique
    # index, so unaccepted invitations are unaffected.
    remove_index :user_invitations, :user_id
    add_index :user_invitations, :user_id, unique: true
  end
end
