module ChangeTrackable
  extend ActiveSupport::Concern

  included do
    has_many :change_log, -> { order(created_at: :desc) }, as: :record, dependent: :destroy, class_name: "Change"

    after_create :record_create_change
    after_update :record_update_change
    after_destroy :record_destroy_change
  end

  private

  def record_create_change
    change_log.create!(user: Current.user, action: "created", record_changes: tracked_attributes)
  end

  def record_update_change
    changes = saved_changes.except("updated_at").reject { |_, (old_val, new_val)| old_val.to_s == new_val.to_s }
    return if changes.empty?

    change_log.create!(user: Current.user, action: "updated", record_changes: tracked(changes))
  end

  def record_destroy_change
    Change.create!(record: self, user: Current.user, action: "destroyed", record_changes: tracked_attributes)
  end

  # An encrypted attribute goes into the log as the ciphertext its column holds, never
  # the plaintext `attributes` returns; everything else goes in as it is, so the log
  # stays queryable. Change#value_for decrypts for a viewer the field policy allows.
  def tracked_attributes
    attributes.merge(encrypted_attribute_names.to_h { |name| [ name, ciphertext_for(name) ] })
  end

  # The previous value of an update is encrypted on demand through the attribute's
  # type, so both sides of the change are ciphertext and neither is a placeholder.
  def tracked(changes)
    changes.to_h do |name, (before, after)|
      if encrypted_attribute_names.include?(name)
        [ name, [ before && self.class.type_for_attribute(name).serialize(before), ciphertext_for(name) ] ]
      else
        [ name, [ before, after ] ]
      end
    end
  end

  def encrypted_attribute_names
    Array(self.class.encrypted_attributes).map(&:to_s)
  end
end
