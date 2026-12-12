# frozen_string_literal: true

require "test_helper"
require "fusion_agent/testing"

# A scripted turn runs everything but the model: no recording, no provider. VCR
# stays on with no cassette, so a request that reached the network would fail.
class FusionAgent::ScriptedResponsesTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  class GetWeatherForecast < Fusion::Agent::Tool
    description "Get the current weather in a given location"
    parameter :location, desc: "The location name"

    def execute(location:) = { location: location, temperature: "32C" }
  end

  class WeatherAgent < Fusion::Agent::Base
    has_role "You are a weather forecaster"
    has_job "give the forecast"
    uses_tool GetWeatherForecast
  end

  class FormAgent < Fusion::Agent::Base
    has_role "You fill in a form"
    has_job "answer in the form's shape"
    answers_with_schema type: "object", properties: { answer: { type: "string" } }
  end

  setup { @engager = users(:craig) }

  test "the agent's reply is the scripted one" do
    script_agent_responses(agent_reply("It is sunny in Miami.")) do
      engagement = @engager.engage_agent!(WeatherAgent, with_message: "Weather in Miami?")
      perform_enqueued_jobs

      assert_equal "It is sunny in Miami.", engagement.reload.agent_response.content
    end
  end

  test "a scripted tool call runs the tool, and the next response answers with its result" do
    script_agent_responses(agent_tool_call(:get_weather_forecast, location: "Miami"), agent_reply("Miami is 32C.")) do
      engagement = @engager.engage_agent!(WeatherAgent, with_message: "Weather in Miami?")
      perform_enqueued_jobs
      engagement.reload

      assert_equal({ "location" => "Miami" }, engagement.ruby_llm_tool_calls.sole.arguments)
      assert_equal %({"location":"Miami","temperature":"32C"}), engagement.messages.find_by(role: "tool").content
      assert_equal "Miami is 32C.", engagement.agent_response.content
    end
  end

  test "a conversation's first reply is judged without a scripted answer for the judge" do
    script_agent_responses(agent_reply("Hello, Craig.")) do
      conversation = @engager.start_conversation!
      conversation.reply_to_agent!("Hi")
      perform_enqueued_jobs

      assert_equal "Hello, Craig.", conversation.reload.agent_response.content
    end
  end

  test "a conversation's scripted reply reaches the pane as it is written" do
    conversation = @engager.start_conversation!

    shown = capture_turbo_stream_broadcasts(@engager) do
      script_agent_responses(agent_reply("Hello, Craig.")) do
        conversation.reply_to_agent!("Hi")
        perform_enqueued_jobs
      end
    end

    streamed = shown.select { |stream| stream["target"] == ActionView::RecordIdentifier.dom_id(conversation, :streamed_reply) }
    assert_includes streamed.first.at_css("template").inner_html, "Hello,"
    assert_equal "Hello, Craig.", conversation.reload.agent_response.content
  end

  test "an agent engaged outside a conversation is not shown as it writes" do
    shown = capture_turbo_stream_broadcasts(@engager) do
      script_agent_responses(agent_reply("It is sunny in Miami.")) do
        @engager.engage_agent!(WeatherAgent, with_message: "Weather in Miami?")
        perform_enqueued_jobs
      end
    end

    assert_empty shown.select { |stream| stream["action"] == "update" }
  end

  test "an answer to a schema is not shown as it is written" do
    User.converses_with FormAgent
    conversation = @engager.start_conversation!

    shown = capture_turbo_stream_broadcasts(@engager) do
      script_agent_responses(agent_reply(%({"answer":"Hello"}))) do
        conversation.reply_to_agent!("Hi")
        perform_enqueued_jobs
      end
    end

    assert_empty shown.select { |stream| stream["action"] == "update" }
  ensure
    User.converses_with ChatAgent
  end

  test "a scripted response that is never used fails the test, saying how many were" do
    failure = assert_raises(Minitest::Assertion) do
      script_agent_responses(agent_reply("One."), agent_reply("Two.")) do
        @engager.engage_agent!(WeatherAgent, with_message: "Weather?")
        perform_enqueued_jobs
      end
    end

    assert_match(/asked the model 1 times, so 1 scripted response was never used/, failure.message)
  end

  test "a request the script has no response for fails the test, naming the request" do
    failure = assert_raises(Minitest::Assertion) do
      script_agent_responses(agent_tool_call(:get_weather_forecast, location: "Miami")) do
        @engager.engage_agent!(WeatherAgent, with_message: "Weather in Miami?")
        perform_enqueued_jobs
      end
    end

    assert_match(/script holds fewer responses/, failure.message)
  end

  test "outside a script, the provider is RubyLLM's own" do
    assert_nil FusionAgent::Testing::ScriptedResponses::Script.current
  end
end
