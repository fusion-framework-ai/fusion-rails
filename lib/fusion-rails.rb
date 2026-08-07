# frozen_string_literal: true

# Bundler requires a gem by its own name. Without this file, `require "fusion-rails"`
# raises LoadError, Bundler swallows it, and the gem is never loaded — which is
# silent, and cost an afternoon.
require_relative "fusion_rails"
