class Change < ApplicationRecord
  skip_callback :create, :after, :record_create_change
  skip_callback :update, :after, :record_update_change
  skip_callback :destroy, :after, :record_destroy_change

  belongs_to :record, polymorphic: true
  belongs_to :user, optional: true

  before_validation :assign_current_user, unless: -> { user.present? }

  private

  def assign_current_user
    self.user = Current.user
  end
end
