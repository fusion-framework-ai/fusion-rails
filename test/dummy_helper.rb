# frozen_string_literal: true

# The Rails half of the suite. test_helper.rb is deliberately Rails-free and defines a
# plain-Ruby User of its own, so the request tests boot test/dummy here instead, in
# their own process (see the Rakefile), and never load that file.
ENV["RAILS_ENV"] = "test"

require_relative "dummy/config/environment"
require "rails/test_help"

ActiveRecord::Schema.verbose = false
load Rails.root.join("db/schema.rb")

module ApiRequests
  def sign_up(email = "ringo@example.com", role: :member)
    User.create!(email_address: email, password: "a-long-enough-password", role: role)
  end

  # The header a client sends. Every call issues a fresh token.
  def bearer(user, permission: :read)
    { "Authorization" => "Bearer #{user.access_tokens.create!(name: "test", permission: permission).token}" }
  end
end

ActionDispatch::IntegrationTest.include ApiRequests
