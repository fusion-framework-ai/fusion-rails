require "test_helper"
require "fusion_rails/cli"

class CLITest < ActiveSupport::TestCase
  # Records the command `rails new` would run, instead of running it.
  class RecordingCLI < FusionRails::CLI
    attr_reader :command

    def system(*command, **)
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

  test "--skip-claude-rules tells the template to install no skills or rules" do
    cli = RecordingCLI.new("my_app", skip_claude_rules: true)
    cli.send(:generate_new_rails_app)

    assert_equal({ "FUSION_SKIP_CLAUDE_RULES" => "1" }, cli.command.first)
  end
end
