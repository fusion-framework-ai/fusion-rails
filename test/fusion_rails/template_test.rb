require "test_helper"
require "fusion_rails/version"

# The Gemfile lines lib/templates/fusion.rb writes for the Fusion gems.
class TemplateTest < ActiveSupport::TestCase
  TEMPLATE = File.expand_path("../../lib/templates/fusion.rb", __dir__)

  # Stands in for the `rails new` generator: records the gems, and runs nothing.
  class Generator
    attr_reader :gems

    def initialize = @gems = {}
    def source_paths = []
    def gem(name, *requirements, **options) = @gems[name] = requirements + [ options ]
    def after_bundle(&) = nil
  end

  test "an app takes the gems from RubyGems, at the version of the installed gem" do
    gems = gems_with({})

    assert_equal [ "~> #{FusionRails::VERSION}", {} ], gems["fusion-rails"]
    assert_equal [ "~> #{FusionRails::VERSION}", {} ], gems["fusion-agent"]
    assert_equal [ "~> #{FusionRails::VERSION}", {} ], gems["fusion-mcp"]
  end

  test "--main takes the gems from main on GitHub" do
    gems = gems_with("FUSION_MAIN" => "1")

    assert_equal [ { github: "fusion-framework-ai/fusion-rails", branch: "main" } ], gems["fusion-rails"]
    assert_equal [ { github: "fusion-framework-ai/fusion-rails", branch: "main" } ], gems["fusion-agent"]
    assert_equal [ { github: "fusion-framework-ai/fusion-rails", branch: "main" } ], gems["fusion-mcp"]
  end

  test "FUSION_RAILS_PATH takes the gems from a checkout, with --main or without" do
    gems = gems_with("FUSION_RAILS_PATH" => "/checkout", "FUSION_MAIN" => "1")

    assert_equal [ { path: "/checkout" } ], gems["fusion-rails"]
    assert_equal [ { path: "/checkout" } ], gems["fusion-agent"]
    assert_equal [ { path: "/checkout" } ], gems["fusion-mcp"]
  end

  test "--skip-agent leaves fusion-agent out, wherever the gems come from" do
    [ {}, { "FUSION_MAIN" => "1" }, { "FUSION_RAILS_PATH" => "/checkout" } ].each do |env|
      gems = gems_with(env.merge("FUSION_SKIP_AGENT" => "1"))

      assert gems.key?("fusion-rails")
      assert_not gems.key?("fusion-agent")
      assert gems.key?("fusion-mcp")
    end
  end

  test "--skip-mcp leaves fusion-mcp out, wherever the gems come from" do
    [ {}, { "FUSION_MAIN" => "1" }, { "FUSION_RAILS_PATH" => "/checkout" } ].each do |env|
      gems = gems_with(env.merge("FUSION_SKIP_MCP" => "1"))

      assert gems.key?("fusion-agent")
      assert_not gems.key?("fusion-mcp")
    end
  end

  private
    SWITCHES = %w[ FUSION_RAILS_PATH FUSION_MAIN FUSION_SKIP_AGENT FUSION_SKIP_MCP ].freeze

    def gems_with(env)
      before = ENV.to_h.slice(*SWITCHES)
      SWITCHES.each { |name| ENV.delete(name) }
      ENV.update(env)
      Generator.new.tap { |generator| generator.instance_eval(File.read(TEMPLATE), TEMPLATE) }.gems
    ensure
      SWITCHES.each { |name| ENV.delete(name) }
      ENV.update(before)
    end
end
