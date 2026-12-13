---
paths: app/agents/**, app/models/**, app/views/**, app/jobs/**
---

# Agents: Fusion rules

## An agent is a declared class; never call a model provider directly

An agent is a class in `app/agents/` that inherits from `ApplicationAgent`. Its declarations write the prompt and choose the model. Never call `RubyLLM.chat` or a provider's API from application code: an agent's turns run in jobs, record every message, and keep their spend. (`agent.md › Declaring an Agent`)

```ruby
# Good
class SummaryAgent < ApplicationAgent
  has_role "You are an editor"
  has_job "summarize an invoice in one sentence, from its details and its line items"
  uses_auto_tool :show_invoice
end

# BAD, DO NOT DO THIS
summary = RubyLLM.chat.ask("Summarize invoice #{invoice.id}").content
```

## A record engages the agent, and keeps the result in `after_agent_turn`

The record includes `Fusion::Agent::Engagable` and calls `engage_agent!`. The turn runs in a job; the record lands what it needs from the reply in `after_agent_turn`. Pass `and_await_response: true` only when the caller must have the reply before it returns. (`agent.md › Engaging an Agent`)

```ruby
# Good
class Invoice < ApplicationRecord
  include Fusion::Agent::Engagable

  def request_summary! = engage_agent!(SummaryAgent, with_message: "Summarize invoice #{id}.")

  def after_agent_turn(engagement)
    update!(summary: engagement.agent_output)
  end
end
```

## A turn can fail; check for it

A failed turn raises nothing: `agent_response` is `nil` and `failed?` is true. Read the reply with `&.`, and check `failed?` where a failure matters. (`agent.md › Failed Turns`)

```ruby
# Good
engagement = engage_agent!(ApprovalReviewAgent, with_message: "Review #{number}.", and_await_response: true)
raise AgentFailure.new(engagement.failed_turn) if engagement.failed?
```

## Ask for structure with a schema, never by parsing prose

When code reads the reply, declare `answers_with_schema` and read `agent_response.parsed`. (`agent.md › Shaping the Reply`)

```ruby
# Good
answers_with_schema({ type: "object", required: %w[verdict],
  properties: { verdict: { type: "string", enum: %w[approve revise] } } })

# BAD, DO NOT DO THIS
verdict = engagement.agent_response.content[/approve|revise/]
```

## An agent reaches records only through the tools it declares, as the user

Grant record tools on the engager with `provides_agent_tool_crud_access_to`, and declare each one the agent uses with `uses_auto_tool`, or several in one line with `uses_auto_tools`. The tools go through each model's policy, so the agent sees and drafts only what its user may. Never write a tool that reads past the policy. (`agent.md › Auto CRUD Tools`)

```ruby
# Good
provides_agent_tool_crud_access_to :invoices, only: [ :index, :show ]

# BAD, DO NOT DO THIS
uses_auto_tool :all_invoices, "Every invoice"
def all_invoices = Invoice.all.as_json
```

## A model the agent drafts needs a top-level auto controller

Auto CRUD tools draft through a model's top-level auto controller. If the model has only nested ones, add a top-level one with `sidebar: false`, and enforce the parent's rules in the model. (`agent.md › Auto CRUD Tools Need a Top-Level Auto Controller`)

## A tool of your own is a model method or a `Fusion::Agent::Tool`

Expose a method of the engager with `uses_auto_tool`, a description and its parameters. Write a `Fusion::Agent::Tool` subclass, in `app/agents/tools/`, only when agents with different engagers share the tool. (`agent.md › Exposing Methods as Tools`, `› Standalone Custom Tools`)

## An MCP client gets an agent's record tools from the agent's declaration

To let a user connect Claude, or another MCP client, to an agent's record tools, run `bin/rails fusion_agent:oauth` and declare `offers_record_tools_over_mcp` in the agent, with the roles that may connect. Each agent that declares it has an endpoint of its own, such as `/agent/mcp/assistant`. The user signs the client in with OAuth, on a page of the application, and the client gets that agent's record tools, as that user. The roles are for MCP alone, and say nothing of who may use the agent in the application. Do not write an MCP server, a tool endpoint or a Doorkeeper initializer of your own, and never give a client a tool that saves a record. (`agent.md › Offering the Record Tools over MCP`)

```ruby
# Good: app/agents/assistant_agent.rb
class AssistantAgent < ApplicationAgent
  offers_record_tools_over_mcp to: :member
end

# BAD, DO NOT DO THIS
post "/mcp", to: "tools#call"
```

## A conversation on a page is `Fusion::Agent::Conversational`

Give a record a conversation with `include Fusion::Agent::Conversational` and `converses_with`. For the signed-in user's assistant, run `bin/rails generate fusion_agent:session_chat`. Do not build a chat. (`agent.md › Adding a General Conversation`, `› Attaching a Conversation to a Record`)

## Dictation is a setting

To let a person speak a reply, set `Fusion::Agent.dictation_model` and the provider's key. The reply form then records, transcribes and fills itself. Do not build a recorder, and do not call a transcription provider yourself. (`agent.md › Dictating a Reply`)

```ruby
# Good: config/initializers/fusion_agent.rb
Fusion::Agent.dictation_model = "scribe_v2_realtime"

# BAD, DO NOT DO THIS
text = RubyLLM.transcribe(params[:audio]).text
```

## Spend is already kept

Every provider request stores its tokens and price. Read them with `Fusion::Agent::Engagement.spend_for`. Do not count tokens yourself. (`agent.md › Spend`)

## Show an agent's progress from `current_activity`

While `agents_working?` is true, show `engagement.current_activity`, in the words `agent_activity_message` or `agent_activity_label` give. Never work out what the agent is doing from timestamps or messages: they report a reply finished while its editor is still rewriting it. (`agent.md › Showing That an Agent Is Working`)

## Hide what the agent is still writing

While `agents_working?` is true, hide any button that acts on the agent's reply, such as Publish. Hide it rather than disable it, because the working message already says why it is gone. (`agent.md › Showing That an Agent Is Working`)

## A conversation streams its reply; never store one unfinished

The conversation pane shows a reply as the model writes it. Do not broadcast the model's words yourself, and never save an unfinished reply in a message: a saved message is the agent's answer to `agents_working?`, `agent_response` and the transcript. (`agent.md › Watching a Reply Arrive`)

## Time a working state with the working classes

Use `working-overlay`, `working-late` and `working-pulse` to time a working state. Never write a timer in JavaScript. (`agent.md › Showing That an Agent Is Working`)
