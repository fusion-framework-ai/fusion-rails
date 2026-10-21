require "test_helper"

# engage_agent! is the host's front door to the agent layer; the turn itself is
# covered in engagement_test. This is the door: what it records on the engagement,
# what it refuses, and when it enqueues.
class Fusion::Agent::EngagableTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  class GreetingTool < Fusion::Agent::Tool
    description "Says hello"

    def execute = "hello"
  end

  class GreetingAgent < Fusion::Agent::Base
    has_role "You greet"
    uses_tool GreetingTool
  end

  setup do
    @engager = users(:craig)
  end

  test "engaging without a message records the engagement and enqueues nothing" do
    assert_no_enqueued_jobs do
      engagement = @engager.engage_agent!(ChatAgent)

      assert_equal "ChatAgent", engagement.agent_type
      assert_equal @engager, engagement.engager
      assert_empty engagement.messages
      assert_equal engagement, @engager.last_agent_engagement
    end
  end

  test "engaging with a message records the user's words and enqueues the agent's turn" do
    engagement = nil
    assert_enqueued_with(job: Fusion::Agent::GenerateResponseJob) do
      engagement = @engager.engage_agent!(ChatAgent, with_message: "Hello there")
    end

    assert_equal [ "user" ], engagement.messages.map(&:role)
    assert_equal "Hello there", engagement.messages.first.content
  end

  test "the last engagement is the newest, whatever its id sorts as" do
    engagements = 6.times.map { @engager.engage_agent!(ChatAgent) }

    assert_equal engagements.last, @engager.last_agent_engagement
  end

  test "the current conversation is the newest thread, whatever its id sorts as" do
    threads = 6.times.map { @engager.start_conversation! }

    assert_equal threads.last, @engager.conversation
  end

  # RubyLLM would otherwise stamp its own default, which an app's initializer may
  # leave elsewhere than DEFAULT_AGENT_MODEL.
  test "an engagement with no model choice runs on the app's default, not RubyLLM's" do
    was = RubyLLM.config.default_model
    RubyLLM.config.default_model = "claude-haiku-4-5"

    engagement = @engager.engage_agent!(ChatAgent)

    assert_equal Fusion::Agent.default_model, engagement.model_id
    assert_not_equal "claude-haiku-4-5", engagement.model_id
  ensure
    RubyLLM.config.default_model = was
  end

  # The words are persisted and the turn enqueued; nothing needs the provider yet.
  test "engaging with a message needs no provider key — the key is the turn's business" do
    was = RubyLLM.config.anthropic_api_key
    RubyLLM.config.anthropic_api_key = nil

    assert_nothing_raised { @engager.engage_agent!(ChatAgent, with_message: "Hello") }
  ensure
    RubyLLM.config.anthropic_api_key = was
  end

  test "the engagement can be pinned to a model other than the agent's" do
    engagement = @engager.engage_agent!(ChatAgent, model: "claude-haiku-4-5")

    assert_equal "claude-haiku-4-5", engagement.model_id
    assert_equal "claude-haiku-4-5", engagement.model.model_id, "RubyLLM's registry row"
  end

  test "an opening tool call is recorded by the name the agent declares" do
    name = GreetingAgent.tool_names.first

    engagement = @engager.engage_agent!(GreetingAgent, opening_with_tool_call: name)

    assert_equal name, engagement.opening_tool_call
  end

  class BrokenGreetingTool < Fusion::Agent::Tool
    description "Greets, then breaks"

    def execute = raise("the greeting failed")
  end

  class BrokenOpeningAgent < Fusion::Agent::Base
    has_role "You open badly"
    uses_tool BrokenGreetingTool
  end

  # A request row with no result would make every later completion unanswerable,
  # and would tell the next turn the opening had happened.
  test "an opening tool that raises leaves no request behind" do
    engagement = @engager.engage_agent!(BrokenOpeningAgent,
      opening_with_tool_call: BrokenOpeningAgent.tool_names.first)

    assert_raises(RuntimeError) { engagement.send(:perform_opening_tool_call) }

    assert_empty engagement.reload.messages
    assert_empty engagement.ruby_llm_tool_calls
  end

  test "an engagement is refused, with the reason, when nothing offered is in the catalogue" do
    was, default = Fusion::Agent.models, Rails.application.config.fusion_agent.default_model
    Fusion::Agent.models = %w[claude-not-a-model]
    Rails.application.config.fusion_agent.default_model = "claude-also-not-a-model"
    RubyLLM::ActiveRecord::Model.delete_all

    error = assert_raises(ArgumentError) { @engager.engage_agent!(ChatAgent) }

    assert_match(/claude-not-a-model/, error.message)
    assert_equal 0, RubyLLM::ActiveRecord::Model.count, "and the catalogue was not dumped in"
  ensure
    Fusion::Agent.models = was
    Rails.application.config.fusion_agent.default_model = default
  end

  # RubyLLM builds each message's attachments as it assembles a turn; a provider
  # file the provider has reaped is sent as text only rather than failing the turn.
  test "a message whose provider file has expired sends only its text" do
    engagement = @engager.engage_agent!(ChatAgent)
    message = engagement.messages.create!(role: :user, content: "Watch this",
      provider_file_id: "files/gone", provider_file_source: "sha", provider_file_expires_at: 1.day.ago)

    assert_empty message.extract_attachments
  end

  test "an opening tool call the agent never declared is refused at the door" do
    error = assert_raises(ArgumentError) do
      @engager.engage_agent!(GreetingAgent, opening_with_tool_call: :farewell)
    end

    assert_match(/declares no farewell tool/, error.message)
    assert_empty @engager.agent_engagements
  end

  test "an engagement can itself engage an agent, as a sub-engagement" do
    parent = @engager.engage_agent!(ChatAgent)

    child = parent.engage_agent!(GreetingAgent)

    assert child.sub_engagement?
    assert_equal parent, child.engager
    assert_equal child, parent.last_agent_engagement
  end
end
