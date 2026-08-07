# frozen_string_literal: true

require "fusion_rails/version"

# A declared dependency the gem's own code (FusionHelper's markdown) reaches for at
# load time — required here rather than left to the host's Bundler.require.
require "redcarpet"

# Each capability keeps the module it had as a standalone gem; consolidation moved
# the files, not the names. Unifying them under one namespace is a later pass.
require "fusion_uuid_keys"
require "fusion_money"
require "fusion_policy"

require "fusion_rails/railtie" if defined?(Rails::Railtie)
