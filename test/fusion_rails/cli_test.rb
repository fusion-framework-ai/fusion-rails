require "test_helper"
require "fusion_rails/cli"

class CLITest < ActiveSupport::TestCase
  # Records the command `rails new` would run, instead of running it.
  class RecordingCLI < FusionRails::CLI
    attr_reader :command, :commands

    def system(*command, **)
      (@commands ||= []) << command
      @command = command
      true
    end
  end

  test "an app gets the agent by default" do
    cli = RecordingCLI.new("my_app")
    cli.send(:generate_new_rails_app)

    assert_equal({}, cli.command.first)
    assert_equal [ "rails", "new", "my_app" ], cli.command[1, 3]
  end

  test "--skip-agent tells the template to leave the agent out" do
    cli = RecordingCLI.new("my_app", skip_agent: true)
    cli.send(:generate_new_rails_app)

    assert_equal({ "FUSION_SKIP_AGENT" => "1" }, cli.command.first)
  end

  test "--skip-mcp tells the template to leave fusion-mcp out" do
    cli = RecordingCLI.new("my_app", skip_mcp: true)
    cli.send(:generate_new_rails_app)

    assert_equal({ "FUSION_SKIP_MCP" => "1" }, cli.command.first)
  end

  test "--skip-claude-rules tells the template to install no skills or rules" do
    cli = RecordingCLI.new("my_app", skip_claude_rules: true)
    cli.send(:generate_new_rails_app)

    assert_equal({ "FUSION_SKIP_CLAUDE_RULES" => "1" }, cli.command.first)
  end

  test "--main tells the template to take both gems from main on GitHub" do
    cli = RecordingCLI.new("my_app", main: true)
    cli.send(:generate_new_rails_app)

    assert_equal({ "FUSION_MAIN" => "1" }, cli.command.first)
  end

  test "only --main checks that GitHub can be reached" do
    without_checkout_path do
      released = RecordingCLI.new("my_app")
      released.send(:verify_repository_access!)
      assert_nil released.commands

      main = RecordingCLI.new("my_app", main: true)
      main.send(:verify_repository_access!)
      assert_equal [ "git", "ls-remote", "--heads", FusionRails::CLI::REPOSITORY ], main.command
    end
  end

  private
    def without_checkout_path
      path = ENV.delete("FUSION_RAILS_PATH")
      yield
    ensure
      ENV["FUSION_RAILS_PATH"] = path if path
    end
end
