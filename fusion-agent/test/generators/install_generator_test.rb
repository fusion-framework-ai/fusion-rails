# frozen_string_literal: true

require "test_helper"
require "rails/generators"
require "rails/generators/testing/behavior"
require "rails/generators/testing/assertions"
require "generators/fusion_agent/install/install_generator"

# What an application receives from the install, and that a second run adds nothing
# twice. Every append here is guarded by a marker string, so the guards are the
# contract: each is exercised by running the generator over its own output.
class InstallGeneratorTest < Rails::Generators::TestCase
  include GeneratorDestinationHelpers

  tests FusionAgent::InstallGenerator
  destination File.expand_path("../tmp/install", __dir__)

  setup do
    prepare_destination
    %w[ app/assets/tailwind config db/migrate test ].each do |dir|
      FileUtils.mkdir_p(File.join(destination_root, dir))
    end
    write "config/routes.rb", "Rails.application.routes.draw do\nend\n"
    # Active Storage is installed through bin/rails, which a generator test has no
    # application for; an existing migration is the installer's own signal to skip.
    write "db/migrate/20260101000000_create_active_storage_tables.active_storage.rb", "# present\n"
    write "test/test_helper.rb", "require \"rails/test_help\"\n"
    write ".env.example", "SECRET_KEY_BASE=\n"
    write "app/assets/tailwind/application.css", %(@import "tailwindcss";\n)
  end

  test "copies the migration for every agent table" do
    run_generator

    assert_migration "db/migrate/create_fusion_agent_tables.rb" do |migration|
      %w[ fusion_agent_engagements fusion_agent_messages fusion_agent_engagement_failures
          fusion_agent_engagement_conclusions
          fusion_agent_engagement_change_proposals ].each do |table|
        assert_match(/create_table :#{table}\b/, migration, "expected the migration to create #{table}")
      end
      assert_match(/to_table: :ruby_llm_models/, migration, "engagements point at RubyLLM's registry")
    end
  end

  # fusion_rails:install runs this with --force. A migration the app already has may
  # already have run, so it stays as it is, under its own timestamp.
  test "keeps an agent tables migration the app already has, even under --force" do
    earlier = "db/migrate/20250101000000_create_fusion_agent_tables.rb"
    write earlier, "# an earlier version, already run\n"

    run_generator [ "--force" ]

    assert_file earlier, "# an earlier version, already run\n"
    assert_equal [ earlier ], Dir.glob("db/migrate/*_create_fusion_agent_tables.rb", base: destination_root)
  end

  # RubyLLM's four tables come from RubyLLM's own template, rendered here, and land
  # first: the engagements table references the registry.
  test "copies RubyLLM's own records migration ahead of the agent tables, and only once" do
    run_generator
    run_generator

    assert_migration "db/migrate/create_ruby_llm_records.rb" do |migration|
      %w[ ruby_llm_models ruby_llm_tool_calls ruby_llm_usages ruby_llm_batches ].each do |table|
        assert_match(/create_table :#{table}\b/, migration, "expected RubyLLM's migration to create #{table}")
      end
    end
    records, agent = %w[ create_ruby_llm_records create_fusion_agent_tables ].map do |name|
      Dir.glob(File.join(destination_root, "db/migrate/*_#{name}.rb")).sole
    end
    assert_operator File.basename(records), :<, File.basename(agent)
  end

  test "copies both initializers" do
    run_generator

    assert_file "config/initializers/fusion_agent.rb", /Fusion::Agent/
    assert_file "config/initializers/fusion_agent.rb", /^  # Fusion::Agent\.dictation_model = "scribe_v2_realtime"$/
    assert_file "config/initializers/fusion_agent.rb", /^  # Fusion::Agent\.offer_tools_over_mcp = true$/
    assert_file "config/initializers/ruby_llm.rb", /RubyLLM\.configure/
    assert_file "config/initializers/ruby_llm.rb", /config\.elevenlabs_api_key = ENV\.fetch\("ELEVENLABS_API_KEY", nil\)/
  end

  test "draws the routes, and only once" do
    run_generator
    run_generator

    assert_file "config/routes.rb" do |routes|
      assert_equal 1, routes.scan("Fusion::Agent.draw_routes(self)").size
    end
  end

  # The registry table is RubyLLM's and seeds itself with the models in use; no
  # roster of models lands in the app any more.
  test "leaves the app's seeds and fixtures alone" do
    write "db/seeds.rb", "# the app's own seeds\n"

    run_generator

    assert_file "db/seeds.rb", /\A# the app's own seeds\n\z/
    assert_no_file "test/fixtures/fusion/agent/llm_models.yml"
  end

  test "appends the test keys, the env keys and the stylesheet, keeping what was there" do
    run_generator

    assert_file "test/test_helper.rb" do |helper|
      assert_match(/require "rails\/test_help"/, helper)
      assert_match(/RubyLLM\.config\.anthropic_api_key/, helper)
      assert_match(/RubyLLM\.config\.elevenlabs_api_key/, helper)
    end
    assert_file ".env.example" do |env|
      assert_match(/SECRET_KEY_BASE=/, env)
      assert_match(/ANTHROPIC_API_KEY/, env)
      assert_match(/ELEVENLABS_API_KEY/, env)
    end
    assert_file "app/assets/tailwind/application.css" do |css|
      assert_match(/@import "tailwindcss";/, css)
      assert_match(/working-pulse/, css)
    end
  end

  test "a second run appends nothing again" do
    appended = %w[ test/test_helper.rb .env.example app/assets/tailwind/application.css ]
    run_generator
    first_run = appended.to_h { |path| [ path, read(path) ] }

    run_generator

    appended.each { |path| assert_equal first_run[path], read(path), "#{path} changed on the second run" }
  end

  test "says where the keys go when the app keeps its tests and env somewhere else" do
    FileUtils.rm File.join(destination_root, "test/test_helper.rb")
    FileUtils.rm File.join(destination_root, ".env.example")

    output = run_generator

    assert_match(/test\/test_helper\.rb not found/, output)
    assert_match(/\.env\.example not found/, output)
  end

  test "copies the Tailwind safelist" do
    run_generator

    assert_file "app/views/layouts/fusion-agent.safelist.html"
  end

  test "brings the mention chips with it, in process" do
    run_generator

    assert_file "app/models/fusion/mention/token.rb"
  end

  test "writes ApplicationAgent, and leaves the app's own alone" do
    run_generator
    assert_file "app/agents/application_agent.rb", /class ApplicationAgent < Fusion::Agent::Base/

    write "app/agents/application_agent.rb", "# the app's own\n"
    run_generator
    assert_file "app/agents/application_agent.rb", "# the app's own\n"
  end

  test "brings the skills and usage rules with it, in process" do
    run_generator

    assert_file ".claude/rules/fusion-rails.md", %r{\.claude/rules/fusion-agent/agents\.md}
    assert_file ".claude/rules/fusion-agent/agents.md"
    assert_file ".claude/.fusion-skills-manifest.json"
  end

  test "--skip-claude-rules brings no skills or usage rules" do
    run_generator [ "--skip-claude-rules" ]

    assert_no_directory ".claude"
  end

  test "pretending writes nothing, the siblings' files included" do
    run_generator [ "--pretend" ]

    assert_no_migration "db/migrate/create_fusion_agent_tables.rb"
    assert_no_file "config/initializers/fusion_agent.rb"
    assert_no_file "app/models/fusion/mention/token.rb"
    assert_no_directory ".claude"
  end

  # Only the copied files come back out: the guarded appends (routes, seeds, test
  # keys, env keys, stylesheet) find their marker and return before Thor's revoke
  # can reach them, which predates this test and which it does not claim otherwise.
  test "destroying removes the copied files and leaves the siblings' files alone" do
    run_generator

    run_generator [], behavior: :revoke

    assert_no_migration "db/migrate/create_fusion_agent_tables.rb"
    assert_no_file "config/initializers/fusion_agent.rb"
    assert_no_file "app/views/layouts/fusion-agent.safelist.html"
    assert_file "app/models/fusion/mention/token.rb"
    assert_file ".claude/rules/fusion-rails.md"
  end

  test "leaves an existing mention token alone" do
    write "app/models/fusion/mention/token.rb", "# the app's own\n"

    run_generator

    assert_file "app/models/fusion/mention/token.rb", /the app's own/
  end
end
