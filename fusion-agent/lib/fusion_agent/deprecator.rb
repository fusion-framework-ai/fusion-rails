# frozen_string_literal: true

require "fusion_rails/deprecator"

module FusionAgent
  # Warns of anything the next minor release removes, as FusionRails.deprecator does.
  def self.deprecator
    @deprecator ||= ActiveSupport::Deprecation.new(FusionRails.removal_version(VERSION), "fusion-agent")
  end
end
