class Change < ApplicationRecord
  skip_change_tracking

  belongs_to :record, polymorphic: true
  belongs_to :user, optional: true

  before_validation :assign_current_user, unless: -> { user.present? }

  # The value a viewer may see for a logged field. A field the record's policy
  # withholds from the viewer renders as "[restricted]", encrypted or not; an
  # encrypted attribute is stored as ciphertext and decrypts for a viewer allowed
  # to read it; anything else is as stored. The viewer is the signed-in person
  # unless one is named.
  def value_for(field, stored, viewer: nil)
    klass = record&.class || record_type.safe_constantize
    return stored unless klass

    # With the record gone there is nothing to ask the policy about, so anything a
    # policy or a cipher guarded stays withheld. The ciphertext itself is still here.
    return (guarded?(klass, field) || encrypted?(klass, field) ? "[restricted]" : stored) if record.nil?

    # The sentinel answers nil? to keep code paths safe, which also makes ERB drop
    # it; its text is what the page should show.
    probe = (viewer && record.respond_to?(:viewed_by) ? record.viewed_by(viewer) : record).public_send(field)
    return probe.to_s if probe.is_a?(FusionPolicy::ForbiddenField)

    encrypted?(klass, field) ? klass.type_for_attribute(field).deserialize(stored) : stored
  end

  # The changes as the log shows them. A money attribute is logged as its two columns,
  # price_amount and price_currency, and reads as one amount, £1,300 → €1,450, the way
  # the record shows it. A change logged with one column and not the other reads as it is.
  def presented_changes
    klass = record&.class || record_type.safe_constantize
    return record_changes unless klass.respond_to?(:reflect_on_all_aggregations)

    presented = record_changes.dup
    klass.reflect_on_all_aggregations.each do |aggregation|
      next unless aggregation.klass == Money

      columns = aggregation.options[:mapping].to_h.invert
      amount_column, currency_column = columns["amount"], columns["currency"]
      next unless presented.key?(amount_column) && presented.key?(currency_column)

      amounts, currencies = presented.delete(amount_column), presented.delete(currency_column)
      presented[aggregation.name.to_s] = amounts.zip(currencies).map { |amount, currency| Money.new(amount, currency).to_s }
    end
    presented
  end

  private

  def guarded?(klass, field)
    klass.respond_to?(:fusion_policy_field_rules) && klass.fusion_policy_field_rules.key?(field.to_sym)
  end

  def encrypted?(klass, field)
    Array(klass.encrypted_attributes).map(&:to_s).include?(field.to_s)
  end

  def assign_current_user
    self.user = Current.user
  end
end
