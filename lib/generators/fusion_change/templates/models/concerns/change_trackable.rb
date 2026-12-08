module ChangeTrackable
  extend ActiveSupport::Concern

  included do
    # No dependent: the log outlives its record, and a destroyed record keeps every change.
    has_many :change_log, -> { order(created_at: :desc) }, as: :record, class_name: "Change"

    after_create :record_create_change
    after_update :record_update_change
    after_destroy :record_destroy_change
  end

  class_methods do
    # For a model whose changes are not worth a log, such as the log itself.
    def skip_change_tracking
      skip_callback :create, :after, :record_create_change
      skip_callback :update, :after, :record_update_change
      skip_callback :destroy, :after, :record_destroy_change
    end

    # The attributes Rails already keeps out of the logs and `inspect`
    # (config.filter_parameters): a password digest, a token, a secret key. The log
    # records that one changed, never its value. Email is left out of the list, so a
    # change of address stays in the log.
    def change_log_filter
      @change_log_filter ||= ActiveSupport::ParameterFilter.new(filter_attributes - [ :email, "email" ])
    end
  end

  private

  def record_create_change
    change_log.create!(user: Current.user, action: "created", record_changes: tracked_attributes)
  end

  # Columns only: an attribute no column holds, such as a name the form sends back,
  # starts every request empty, so saving the form would log it as changed.
  def record_update_change
    changes = saved_changes.slice(*self.class.column_names).except("updated_at").reject { |_, (old_val, new_val)| old_val.to_s == new_val.to_s }
    return if changes.empty?

    change_log.create!(user: Current.user, action: "updated", record_changes: tracked(with_currencies(changes)))
  end

  def record_destroy_change
    Change.create!(record: self, user: Current.user, action: "destroyed", record_changes: tracked_attributes)
  end

  # An encrypted attribute goes into the log as the ciphertext its column holds, never
  # the plaintext `attributes` returns; a filtered one goes in as "[FILTERED]"; anything
  # else goes in as it is, so the log stays queryable. Change#value_for decrypts for a
  # viewer the field policy allows.
  def tracked_attributes
    logged = attributes.slice(*self.class.column_names).to_h { |name, value| [ name, filtered(name, value) ] }
    logged.merge(encrypted_attribute_names.to_h { |name| [ name, ciphertext_for(name) ] })
  end

  # The previous value of an update is encrypted on demand through the attribute's
  # type, so both sides of the change are ciphertext and neither is a placeholder.
  def tracked(changes)
    changes.to_h do |name, (before, after)|
      if encrypted_attribute_names.include?(name)
        [ name, [ before && self.class.type_for_attribute(name).serialize(before), ciphertext_for(name) ] ]
      else
        [ name, [ filtered(name, before), filtered(name, after) ] ]
      end
    end
  end

# A money attribute is two columns. A change to one is logged with the other, so the
# log can show the amount with its currency as it stood at the time.
def with_currencies(changes)
  money_columns.each do |amount_column, currency_column|
    [ [ amount_column, currency_column ], [ currency_column, amount_column ] ].each do |changed, other|
      changes[other] = [ self[other], self[other] ] if changes.key?(changed) && !changes.key?(other)
    end
  end
  changes
end

def money_columns
  return [] unless self.class.respond_to?(:reflect_on_all_aggregations)

  self.class.reflect_on_all_aggregations.select { |aggregation| aggregation.klass == Money }.map do |aggregation|
    columns = aggregation.options[:mapping].to_h.invert
    [ columns["amount"], columns["currency"] ]
  end
end

  def filtered(name, value)
    self.class.change_log_filter.filter_param(name, value)
  end

  def encrypted_attribute_names
    Array(self.class.encrypted_attributes).map(&:to_s)
  end
end
