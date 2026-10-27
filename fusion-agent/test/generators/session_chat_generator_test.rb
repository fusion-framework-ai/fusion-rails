# frozen_string_literal: true

require "test_helper"
require "rails/generators"
require "rails/generators/testing/behavior"
require "rails/generators/testing/assertions"
require "generators/fusion_agent/session_chat/session_chat_generator"

class SessionChatGeneratorTest < Rails::Generators::TestCase
  include GeneratorDestinationHelpers

  tests FusionAgent::SessionChatGenerator
  destination File.expand_path("../tmp/session_chat", __dir__)

  setup do
    prepare_destination
    %w[ app/models app/controllers app/views/layouts config ].each do |dir|
      FileUtils.mkdir_p(File.join(destination_root, dir))
    end
    write "app/models/user.rb", "class User < ApplicationRecord\nend\n"
    write "config/routes.rb", "Rails.application.routes.draw do\nend\n"
    write "app/views/layouts/_navbar.html.erb", %(    <%= render "layouts/navbar/user" %>\n)
  end

  test "exempts the sign-in actions from the verification net, beside allow_unauthenticated_access" do
    write "app/controllers/sessions_controller.rb", scaffold_sessions_controller

    run_generator

    assert_file "app/controllers/sessions_controller.rb" do |controller|
      assert_match(/include FusionPolicy::Authorizable/, controller)
      assert_match(
        /^  allow_unauthenticated_access only: %i\[ new create \]\n(?:  #[^\n]*\n)*  skip_after_action :verify_fusion_authorization, only: %i\[ new create \]\n/,
        controller
      )
    end
  end

  test "the chat page wears the application's chrome: one layout call, for every action" do
    write "app/controllers/sessions_controller.rb", scaffold_sessions_controller

    run_generator

    assert_file "app/controllers/sessions_controller.rb" do |controller|
      assert_equal 1, controller.scan(/^\s*layout /).length
      assert_match(/layout -> \{ action_name == "show" \? "auto" : "auth" \}/, controller)
    end
  end

  test "an unqualified allow_unauthenticated_access gets an unqualified exemption" do
    write "app/controllers/sessions_controller.rb",
      scaffold_sessions_controller.sub("allow_unauthenticated_access only: %i[ new create ]", "allow_unauthenticated_access")

    run_generator

    assert_file "app/controllers/sessions_controller.rb", /^  skip_after_action :verify_fusion_authorization\n/
  end

  test "re-running over a chat scaffolded before the exemption adds it once" do
    write "app/controllers/sessions_controller.rb", scaffold_sessions_controller.sub(
      "class SessionsController < ApplicationController\n",
      "class SessionsController < ApplicationController\n  include FusionPolicy::Authorizable\n\n" \
      "  def show\n    @engagement = Current.user.start_conversation!\n  end\n\n"
    )

    run_generator
    run_generator

    assert_file "app/controllers/sessions_controller.rb" do |controller|
      assert_equal 1, controller.scan("skip_after_action :verify_fusion_authorization").size
      assert_equal 1, controller.scan("start_conversation!").size
    end
  end

  test "says so when there is no allow_unauthenticated_access to sit beside" do
    write "app/controllers/sessions_controller.rb",
      scaffold_sessions_controller.sub("  allow_unauthenticated_access only: %i[ new create ]\n", "")

    output = run_generator

    assert_match(/by hand/, output)
    assert_file "app/controllers/sessions_controller.rb" do |controller|
      assert_no_match(/skip_after_action/, controller)
    end
  end

  test "requires the conversation helpers in the test helper, once" do
    write "app/controllers/sessions_controller.rb", scaffold_sessions_controller
    write "test/test_helper.rb", "require \"rails/test_help\"\n"

    run_generator
    run_generator

    assert_file "test/test_helper.rb" do |helper|
      assert_equal 1, helper.scan('require "fusion_agent/testing"').size
    end
    assert_file "test/system/agent_turn_test.rb", /submit_agent_message "Reply with the single word CANARY."/
    assert_file "test/system/agent_turn_test.rb", /assert_agent_response_contains "CANARY"/
    assert_file "test/system/agent_turn_test.rb", /script_agent_responses\(agent_reply\("CANARY"\)\)/
    assert_no_file "test/vcr_cassettes/fusion_agent/canary.yml"
  end

  test "puts the provider key beside the system-test env in CI once the round trip is in, once" do
    write "app/controllers/sessions_controller.rb", scaffold_sessions_controller
    write "test/system/assistant_round_trip_test.rb", "# the journey\n"
    write ".github/workflows/ci.yml", scaffold_ci

    run_generator
    run_generator

    assert_file ".github/workflows/ci.yml" do |workflow|
      assert_equal 1, workflow.scan("ANTHROPIC_API_KEY: ${{ secrets.ANTHROPIC_API_KEY }}").size
      assert_match(/Run System Tests\n        env:\n          ANTHROPIC_API_KEY/, workflow)
    end
  end

  test "leaves CI alone when there is no round trip to run there" do
    write "app/controllers/sessions_controller.rb", scaffold_sessions_controller
    write ".github/workflows/ci.yml", scaffold_ci

    run_generator

    assert_file ".github/workflows/ci.yml" do |workflow|
      assert_no_match(/ANTHROPIC_API_KEY/, workflow)
    end
  end

  # A standing rule to announce a form was followed with no form behind it; the
  # announcement comes only in a proposal tool's result.
  test "the session agent's standing rules never tell it to announce a form" do
    write "app/controllers/sessions_controller.rb", scaffold_sessions_controller

    run_generator

    assert_file "app/agents/session_agent.rb" do |agent|
      assert_no_match(/form is below the conversation/, agent)
    end
  end

  test "writes the session agent under ApplicationAgent, and ApplicationAgent when the app has none" do
    write "app/controllers/sessions_controller.rb", scaffold_sessions_controller

    run_generator

    assert_file "app/agents/application_agent.rb", /class ApplicationAgent < Fusion::Agent::Base/
    assert_file "app/agents/session_agent.rb", /class SessionAgent < ApplicationAgent/
  end

  test "the user converses through User::AgentAssisted, joined to User's include line once" do
    write "app/models/user.rb", "class User < ApplicationRecord\n  include Authenticatable, Role\nend\n"
    write "app/controllers/sessions_controller.rb", scaffold_sessions_controller

    run_generator %w[ people ]
    run_generator %w[ people ]

    assert_file "app/models/user.rb", "class User < ApplicationRecord\n  include Authenticatable, Role, AgentAssisted\nend\n"
    assert_file "app/models/user/agent_assisted.rb" do |concern|
      assert_match(/include Fusion::Agent::Conversational/, concern)
      assert_match(/converses_with SessionAgent\n    provides_agent_tool_crud_access_to :people\n/, concern)
    end
  end

  test "leaves the app's own ApplicationAgent alone" do
    write "app/controllers/sessions_controller.rb", scaffold_sessions_controller
    write "app/agents/application_agent.rb", "# the app's own\n"

    run_generator

    assert_file "app/agents/application_agent.rb", "# the app's own\n"
  end

  test "says so when the workflow has no system-test step to put the key in" do
    write "app/controllers/sessions_controller.rb", scaffold_sessions_controller
    write "test/system/assistant_round_trip_test.rb", "# the journey\n"
    write ".github/workflows/ci.yml", "jobs:\n  test:\n    steps: []\n"

    output = run_generator

    assert_match(/secrets\.ANTHROPIC_API_KEY/, output)
    assert_file ".github/workflows/ci.yml" do |workflow|
      assert_no_match(/ANTHROPIC_API_KEY/, workflow)
    end
  end

  private
    # The sessions controller as `fusion new` ships it.
    def scaffold_sessions_controller
      <<~RUBY
        class SessionsController < ApplicationController
          layout "auth", only: %i[ new create ]
          allow_unauthenticated_access only: %i[ new create ]
          rate_limit to: 10, within: 3.minutes, only: :create, with: -> { redirect_to new_session_path, alert: "Try again later." }

          def new
            @open_panel = params[:panel]
          end

          def destroy
            terminate_session
            redirect_to new_session_path, status: :see_other
          end
        end
      RUBY
    end

    # The system-test step as rails new writes it.
    def scaffold_ci
      <<~YAML
        jobs:
          system-test:
            steps:
              - name: Run System Tests
                env:
                  RAILS_ENV: test
                run: bin/rails db:test:prepare test:system
      YAML
    end
end
