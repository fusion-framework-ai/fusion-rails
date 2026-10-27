# How a user is named. Sign-up, Google sign-in and an invitation give a user a first
# and last name; a user from before names were asked for goes by their email address.
module User::Contactable
  extend ActiveSupport::Concern

  def name = [ first_name, last_name ].compact_blank.join(" ").presence || email_address
  def initials = [ first_name, last_name ].compact_blank.map { it[0].upcase }.join.presence || email_address[0].upcase
end
