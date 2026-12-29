# frozen_string_literal: true

module FusionAgent
  # Always fusion-rails' version: the two gems are released together, and
  # `rake release:prepare` sets both from FUSION_VERSION.
  VERSION = "0.2.0.alpha"
  MINIMUM_RUBY_VERSION = ">= 4.0"
end
