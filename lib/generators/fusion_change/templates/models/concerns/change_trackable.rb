module ChangeTrackable
  extend ActiveSupport::Concern

  included do
    has_many :change_log, -> { order(created_at: :desc) }, as: :record, dependent: :destroy, class_name: "Change"

    after_create  :record_create_change
    after_update  :record_update_change
    after_destroy :record_destroy_change
  end

  private

  def record_create_change
    change_log.create!(user: Current.user, action: "created", record_changes: attributes)
  end

  def record_update_change
    changes = saved_changes.except("updated_at").reject { |_, (old_val, new_val)| old_val.to_s == new_val.to_s }
    return if changes.empty?

    change_log.create!(user: Current.user, action: "updated", record_changes: changes)
  end

  def record_destroy_change
    Change.create!(record: self, user: Current.user, action: "destroyed", record_changes: attributes)
  end
end
