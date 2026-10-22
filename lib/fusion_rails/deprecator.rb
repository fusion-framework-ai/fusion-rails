# frozen_string_literal: true

require "active_support"
require "active_support/deprecation"

module FusionRails
  # Warns of anything the next minor release removes, as Rails' own gems do:
  #
  #   FusionRails.deprecator.warn("old_option: is deprecated. Pass new_option: instead.")
  #
  # The application's deprecation settings govern it, through Rails.application.deprecators.
  def self.deprecator
    @deprecator ||= ActiveSupport::Deprecation.new(removal_version(VERSION), "fusion-rails")
  end

  # Before 1.0 a minor release removes what the one before it deprecated; after 1.0,
  # a major release does.
  def self.removal_version(version)
    major, minor = Gem::Version.new(version).segments
    major.zero? ? "0.#{minor + 1}" : "#{major + 1}.0"
  end
end
