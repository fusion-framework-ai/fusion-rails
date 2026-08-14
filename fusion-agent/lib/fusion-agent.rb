# frozen_string_literal: true

# Bundler requires a gem by its own name. Without this file, `require "fusion-agent"`
# raises LoadError, Bundler swallows it, and the gem is never loaded — which is
# silent, and cost an afternoon (see fusion-rails.rb, same lesson).
require_relative "fusion_agent"
