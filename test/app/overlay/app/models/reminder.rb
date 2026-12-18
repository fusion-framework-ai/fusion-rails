# Its subject is polymorphic, so each row of the reminders index links to the subject's
# page, for the system test of a link inside the rows.
class Reminder < ApplicationRecord
  belongs_to :subject, polymorphic: true

  policy everything: :member
  has_auto_controller
end
