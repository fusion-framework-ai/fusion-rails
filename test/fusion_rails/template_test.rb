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

  test "an app takes both gems from RubyGems, at the version of the installed gem" do
    gems = gems_with({})

    assert_equal [ "~> #{FusionRails::VERSION}", {} ], gems["fusion-rails"]
    assert_equal [ "~> #{FusionRails::VERSION}", {} ], gems["fusion-agent"]
    assert_not gems.key?("fusion-mcp")
  end

  test "--mcp adds fusion-mcp, from wherever the gems come" do
    { {} => [ "~> #{FusionRails::VERSION}", {} ],
      { "FUSION_MAIN" => "1" } => [ { github: "fusion-framework-ai/fusion-rails", branch: "main" } ],
      { "FUSION_RAILS_PATH" => "/checkout" } => [ { path: "/checkout" } ] }.each do |env, line|
      assert_equal line, gems_with(env.merge("FUSION_MCP" => "1"))["fusion-mcp"]
    end
  end

  test "--main takes both gems from main on GitHub" do
    gems = gems_with("FUSION_MAIN" => "1")

    assert_equal [ { github: "fusion-framework-ai/fusion-rails", branch: "main" } ], gems["fusion-rails"]
    assert_equal [ { github: "fusion-framework-ai/fusion-rails", branch: "main" } ], gems["fusion-agent"]
  end

  test "FUSION_RAILS_PATH takes both gems from a checkout, with --main or without" do
    gems = gems_with("FUSION_RAILS_PATH" => "/checkout", "FUSION_MAIN" => "1")

    assert_equal [ { path: "/checkout" } ], gems["fusion-rails"]
    assert_equal [ { path: "/checkout" } ], gems["fusion-agent"]
  end

  test "--skip-agent leaves fusion-agent out, wherever the gems come from" do
    [ {}, { "FUSION_MAIN" => "1" }, { "FUSION_RAILS_PATH" => "/checkout" } ].each do |env|
      gems = gems_with(env.merge("FUSION_SKIP_AGENT" => "1"))

      assert gems.key?("fusion-rails")
      assert_not gems.key?("fusion-agent")
    end
  end

  private
    SWITCHES = %w[ FUSION_RAILS_PATH FUSION_MAIN FUSION_SKIP_AGENT FUSION_MCP ].freeze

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
