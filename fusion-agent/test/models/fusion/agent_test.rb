require "test_helper"

class AgentTest < ActiveSupport::TestCase
  class EmptyAgent < Fusion::Agent::Base
  end

  class WeatherTool < Fusion::Agent::Tool
    description "Get the weather"
    parameter :location, desc: "City name"
    def execute(location:) = {}
  end

  class WeatherAgent < Fusion::Agent::Base
    has_role "You are a weather forecaster"
    has_job "provide the forecast"
    additionally "Be concise."
    uses_model "gpt-4o"
    uses_tool WeatherTool
  end

  test "default role, job, model, and engager context" do
    assert_equal "You are a helpful agent", EmptyAgent.role
    assert_equal "Help the user", EmptyAgent.job
    assert_nil EmptyAgent.model
    assert_nil EmptyAgent.context_for(users(:craig))
  end

  class ForecastReportAgent < Fusion::Agent::Base
    has_role "You are a weather forecaster"
    has_job "write the forecast report"
    expects_output "ONLY the report markdown — no preamble."
  end

  test "instructions combine role, job, and additionally" do
    assert_equal(
      "You are a weather forecaster.\nYour job is to provide the forecast.\nBe concise.",
      WeatherAgent.instructions)
  end

  test "expects_output declares the deliverable's shape, appended to the instructions" do
    assert_equal(
      "You are a weather forecaster.\nYour job is to write the forecast report.\n" \
      "You must output: ONLY the report markdown — no preamble.",
      ForecastReportAgent.instructions)
    assert_nil EmptyAgent.expected_output
  end

  test "uses_model sets the model" do
    assert_equal "gpt-4o", WeatherAgent.model
  end

  test "tools_for instantiates registered tools with the engager" do
    engager = users(:craig)
    tools = WeatherAgent.tools_for(engager)

    assert_equal 1, tools.size
    assert_instance_of WeatherTool, tools.first
    assert_equal engager, tools.first.engager
  end

  # A stand-in engager: uses_auto_tool calls the declared method on whatever
  # engager the agent is engaged through.
  class WeatherStation
    attr_reader :readings

    def initialize
      @readings = []
    end

    def record_reading(city:, temperatures: [], conditions: nil)
      raise ActiveRecord::RecordInvalid.new(User.new.tap { it.errors.add(:base, "City unknown") }) if city == "Atlantis"
      @readings << [ city, temperatures ]
      { recorded: city, count: temperatures.size }
    end
  end

  class RecorderAgent < Fusion::Agent::Base
    uses_auto_tool :record_reading,
      "Record a temperature reading for a city",
      city: "The city name, e.g. Lisbon",
      temperatures: { type: :array, required: false, desc: "Readings in °C" },
      conditions: { enum: %i[clear cloudy rain], required: false, desc: "The sky" }
  end

  class GrantsAgent < Fusion::Agent::Base
    uses_auto_tools :find_invoices, :show_invoice, :new_invoice
  end

  test "uses_auto_tools grants each engager-provided tool, in order" do
    assert_equal %i[ find_invoices show_invoice new_invoice ], GrantsAgent.registered_tools
  end

  test "uses_auto_tool registers a named tool class carrying the declared schema" do
    assert_equal [ RecorderAgent::RecordReadingTool ], RecorderAgent.registered_tools

    tool = RecorderAgent::RecordReadingTool.new
    assert_equal "record_reading", tool.name
    assert_equal "Record a temperature reading for a city", tool.description
    assert_equal({
      "type" => "object", "additionalProperties" => false, "required" => [ "city" ],
      "properties" => {
        "city" => { "type" => "string", "description" => "The city name, e.g. Lisbon" },
        "temperatures" => { "type" => "array", "description" => "Readings in °C",
                            "items" => { "type" => "string" } },
        "conditions" => { "type" => "string", "description" => "The sky",
                          "enum" => %w[clear cloudy rain] } }
    }, tool.parameters_schema)
  end

  test "an auto tool calls the method on the engager, absorbing an explicit null array" do
    station = WeatherStation.new
    tool = RecorderAgent::RecordReadingTool.new(station)

    result = tool.execute(city: "Lisbon", temperatures: [ 21, 24 ])
    assert_equal({ "recorded" => "Lisbon", "count" => 2 }, result)

    tool.execute(city: "Porto", temperatures: nil)
    assert_equal [ [ "Lisbon", [ 21, 24 ] ], [ "Porto", [] ] ], station.readings
  end

  test "the model's mistakes come back as errors it can correct" do
    tool = RecorderAgent::RecordReadingTool.new(WeatherStation.new)

    assert_match "wind", tool.execute(city: "Lisbon", wind: "high")[:error]
    assert_equal [ "City unknown" ], tool.execute(city: "Atlantis")[:error]
  end

  test "a declared enum binds the model, and never reaches the engager unbound" do
    station = WeatherStation.new
    tool = RecorderAgent::RecordReadingTool.new(station)

    assert_equal({ error: 'conditions must be one of: clear, cloudy, rain. "foggy" is not.' },
      tool.execute(city: "Lisbon", conditions: "foggy"))
    assert_empty station.readings, "the engager is never called with a value nobody declared"

    assert_equal({ "recorded" => "Porto", "count" => 0 },
      tool.execute(city: "Porto", conditions: "rain"))
  end

  # The documented shape for an agent-neutral tool: a named subclass of an exposing
  # class. RubyLLM copies the declared parameters down; the enums must follow.
  class NamedRecorderTool < Fusion::Agent::Tool.exposing(:record_reading,
    "Record a reading", city: "The city", conditions: { enum: %i[clear rain], desc: "The sky" })
  end

  test "a named subclass of an exposing tool keeps its enums" do
    tool = NamedRecorderTool.new(WeatherStation.new)

    assert_equal %w[clear rain], tool.parameters_schema.dig("properties", "conditions", "enum")
    assert_match(/must be one of/, tool.execute(city: "Lisbon", conditions: "foggy")[:error])
  end

  class OpenSchemaAgent < Fusion::Agent::Base
    has_role "You answer with a schema that says nothing about extra properties"
    answers_with_schema({ type: "object", required: %w[place],
      properties: { place: { type: "string" }, readings: { type: "array", items: { type: "object", properties: { at: { type: "string" } } } } } })
  end

  # Anthropic refuses an object schema that does not close itself; the declaration
  # closes every object the developer left open, as the tool schema does.
  test "answers_with_schema closes every object in the schema" do
    schema = OpenSchemaAgent.answer_schema
    assert_equal false, schema[:additionalProperties]
    assert_equal false, schema.dig(:properties, :readings, :items, :additionalProperties)
    assert_nil schema.dig(:properties, :place, :additionalProperties)
    assert_equal %w[place], schema[:required]
  end

  class ConfiguredAgent < Fusion::Agent::Base
    has_role "You are configured every way there is"
    max_tokens_per_turn 9_000
    searches_the_web
    uses_tool WeatherTool
    answers_with_schema({ type: "object", properties: { verdict: { type: "string", enum: %w[yes no] } },
                          required: %w[verdict], additionalProperties: false })
    calls_tools choice: :required, calls: :one
    caches_prompt ttl: "1h"
    falls_back_to "claude-sonnet-5", on: [ RubyLLM::RateLimitError ]
    thinks effort: :low

    def self.context_for(engager) = "The engager is #{engager.email_address}."
  end

  # The declarations compose a RubyLLM::Agent once per class, and applying it to
  # an engagement configures RubyLLM's chat.
  test "the declarations compose a RubyLLM agent, applied to the engagement's chat" do
    composed = ConfiguredAgent.ruby_llm_agent
    assert_operator composed, :<, RubyLLM::Agent
    assert_same composed, ConfiguredAgent.ruby_llm_agent

    engagement = users(:craig).engage_agent!(ConfiguredAgent)
    engagement.send(:apply_agent)
    chat = engagement.to_llm

    assert_equal 9_000, chat.max_output_tokens
    assert_equal [ :weather ], chat.tools.keys
    assert_equal :web_search, chat.provider_tools.sole[:name]
    assert_equal %w[yes no], chat.schema.dig(:schema, :properties, :verdict, :enum)
    assert_equal :required, chat.tool_options[:choice]
    assert_equal :one, chat.tool_options[:calls]
    assert_equal({ ttl: "1h" }, chat.caching)
    assert_equal :low, chat.thinking[:effort]
    assert_equal [ "claude-sonnet-5" ], chat.fallbacks.map(&:id)
    assert_includes engagement.messages.where(role: :system).sole.content,
      "The engager is #{users(:craig).email_address}."
  end

  test "a declaration RubyLLM refuses fails at class load, not on the first turn" do
    assert_raises(ArgumentError) { Class.new(Fusion::Agent::Base) { thinks effort: :low, budget: nil } }
    assert_raises(ArgumentError) { Class.new(Fusion::Agent::Base) { calls_tools choice: :bogus } }
    assert_raises(ArgumentError) { Class.new(Fusion::Agent::Base) { calls_tools calls: :some } }
    assert_raises(ArgumentError) { Class.new(Fusion::Agent::Base) { falls_back_to } }
    assert_raises(ArgumentError) { Class.new(Fusion::Agent::Base) { falls_back_to 123 } }
  end

  test "an agent offers its record tools over MCP to the roles it names, and to no one until it does" do
    assert ChatAgent.offered_over_mcp_to?(users(:barret))
    assert_not ChatAgent.offered_over_mcp_to?(users(:sam))
    assert_not FormAgent.offered_over_mcp_to?(users(:barret))

    assert_equal [ ChatAgent, DirectoryAgent ], Fusion::Agent::Base.offered_over_mcp
    assert_equal [ DirectoryAgent ], Fusion::Agent::Base.offered_over_mcp_to(users(:sam))
  end

  test "an agent offered to anyone is offered to a user of any role" do
    open_to_all = Class.new(Fusion::Agent::Base) { offers_record_tools_over_mcp to: :anyone }

    assert open_to_all.offered_over_mcp_to?(users(:barret))
    assert open_to_all.offered_over_mcp_to?(users(:sam))
  end

  test "offering the record tools over MCP needs a role" do
    assert_raises(ArgumentError) { Class.new(Fusion::Agent::Base) { offers_record_tools_over_mcp } }
    assert_raises(ArgumentError) { Class.new(Fusion::Agent::Base) { offers_record_tools_over_mcp to: [] } }
  end

  test "an agent's MCP endpoint is named for its class" do
    namespaced = Class.new(Fusion::Agent::Base) { def self.name = "Billing::LateInvoiceAgent" }

    assert_equal "chat", ChatAgent.mcp_name
    assert_equal "billing-late-invoice", namespaced.mcp_name
    assert_equal "Billing Late Invoice", namespaced.mcp_title
  end

  test "searching the web is read when the turn is composed, not when the class was" do
    agent = Class.new(Fusion::Agent::Base) { has_role "You will search later" }
    engagement = users(:craig).engage_agent!(EmptyAgent)
    agent.ruby_llm_agent
    agent.searches_the_web

    agent.ruby_llm_agent.new(chat: engagement, engagement: engagement)

    assert_equal :web_search, engagement.to_llm.provider_tools.sole[:name]
  end

  test "the output budget is read on every turn, so the app's default can change at runtime" do
    was = Fusion::Agent.default_output_token_limit
    engagement = users(:craig).engage_agent!(EmptyAgent)
    engagement.send(:apply_agent)
    assert_equal was, engagement.to_llm.max_output_tokens

    Fusion::Agent.default_output_token_limit = was + 1
    engagement.send(:apply_agent)
    assert_equal was + 1, engagement.to_llm.max_output_tokens
  ensure
    Fusion::Agent.default_output_token_limit = was
  end

  test "an agent declaring nothing optional composes an agent that declares nothing optional" do
    engagement = users(:craig).engage_agent!(EmptyAgent)
    engagement.send(:apply_agent)
    chat = engagement.to_llm

    assert_equal Fusion::Agent.default_output_token_limit, chat.max_output_tokens
    assert_nil chat.schema
    assert_nil chat.thinking
    assert_nil chat.caching
    assert_empty chat.fallbacks
    assert_empty chat.provider_tools
  end

  test "an agent class comes from the class or its name, and from nothing else" do
    assert_equal WeatherAgent, Fusion::Agent::Base.agent_class_for(WeatherAgent)
    assert_equal WeatherAgent, Fusion::Agent::Base.agent_class_for("AgentTest::WeatherAgent")

    assert_raises(ArgumentError) { Fusion::Agent::Base.agent_class_for("User") }
    assert_raises(ArgumentError) { Fusion::Agent::Base.agent_class_for("Kernel.exit") }
  end

  # Which writers are edited is each app's declaration to make and test; the
  # library's own guarantee is that its own agents end the line.
  test "the gem's own agents declare no editor" do
    assert_nil Fusion::Agent::Agents::BackgroundResearchAgent.output_editor
    assert_nil Fusion::Agent::Agents::ResponsivenessJudgeAgent.output_editor
  end
end
