class AddUserToUserInvitations < ActiveRecord::Migration[<%= ActiveRecord::Migration.current_version %>]
  def change
    _primary_key_type, foreign_key_type = primary_and_foreign_key_types

    add_reference :user_invitations, :user, foreign_key: true, type: foreign_key_type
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
