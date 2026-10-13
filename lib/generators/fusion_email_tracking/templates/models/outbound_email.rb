class OutboundEmail < ApplicationRecord
  policy visible_to: :admin

  has_auto_controller key_attributes: [:sent_to, :subject, :sent_at], sidebar: { icon: "envelope", group: "Notifications" }

  alias_attribute :name, :subject

  def sent_to
    to.join(", ")
  end

  def sent_by
    from.join(", ")
  end
end
