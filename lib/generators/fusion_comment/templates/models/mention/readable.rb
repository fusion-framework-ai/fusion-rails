module Mention::Readable
  extend ActiveSupport::Concern

  included do
    scope :unread, -> { where(read_at: nil) }
  end

  def read!
    update!(read_at: Time.current) unless read?
  end

  def read? = read_at.present?
end
