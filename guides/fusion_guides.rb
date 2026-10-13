# frozen_string_literal: true

require "cgi/escape"
require "did_you_mean"
require "digest"
require "erb"
require "fileutils"
require "yaml"
require "nokogiri"
require "redcarpet"
require "rouge"

module FusionGuides
  ROOT = File.expand_path("..", __dir__)
  SOURCE = File.expand_path("source", __dir__)
  ASSETS = File.expand_path("assets", __dir__)
  OUTPUT = File.expand_path("output", __dir__)

  Finding = Struct.new(:path, :line, :message) do
    def to_s
      [ path, line ].compact.join(":") + ": #{message}"
    end
  end
end

require_relative "fusion_guides/catalogue"
require_relative "fusion_guides/guide"
require_relative "fusion_guides/links"
require_relative "fusion_guides/markdown/renderer"
require_relative "fusion_guides/markdown"
require_relative "fusion_guides/linter"
require_relative "fusion_guides/view"
require_relative "fusion_guides/generator"
