# Agents

In Fusion, a model declares its agents the way it declares its policies and its controllers. Fusion builds the tools over the records the user may see, the conversation on the record's page, and a stored history of every exchange with what it cost.

Fusion agents run on [RubyLLM](https://rubyllm.com), the Ruby library that gives one API across Anthropic, OpenAI, Gemini and a dozen more providers. RubyLLM provides the chat, the tool calls, the structured output and the registry of models and their prices. Fusion adds the record that engages the agent, the job each reply runs in, the policy that scopes its tools, and the conversation on the page. RubyLLM's documentation applies here too: `uses_model` takes any model in its registry, and a custom tool uses its `parameter` and `execute`.

--------------------------------------------------------------------------------

## Engagements

An engagement is an agent doing a job for a record. The record engages the agent with a message, the agent replies in a turn, and the record keeps what it needs from the reply.

### Declaring an Agent

An agent is a class in `app/agents/` that inherits from `ApplicationAgent`, which `bin/rails fusion_agent:install` writes as a subclass of `Fusion::Agent::Base`. Its declarations write the system prompt, choose the model and shape the reply:

```ruby
# app/agents/dunning_letter_agent.rb
class DunningLetterAgent < ApplicationAgent
  has_role "You are a credit controller"
  has_job "write the reminder letter for an overdue invoice"
  additionally "Quote the invoice number, the amount due and the due date."
  expects_output "ONLY the finished letter, in markdown, with no preamble."
  uses_model "claude-opus-5-5"
  max_tokens_per_turn 32_000
  output_edited_by HouseStyleEditorAgent
end
```

* `has_role` and `has_job` open the system prompt: the role as given, then "Your job is to" and the job. `additionally` adds instructions. `expects_output` says the form of the reply, after "You must output:".
* `uses_model` names the model. An engagement's `model:` option comes first, then `uses_model`, then the application's default model; see [Setting the Default Model](#setting-the-default-model).
* `max_tokens_per_turn` caps the tokens a turn writes. The model's thinking counts against it, so set it well above the reply you ask for.
* `expects_turns` says how many replies the agent expects to need, for the progress shown on the page and for concluding.
* `output_edited_by` names an agent that edits every reply: `agent_output` is the edited text, and `agent_response` the text before it. The editor is an agent of your own whose job is to return the text it is given, edited. `briefed_by` names an agent that researches the first message, in a background job before the first turn; every later turn's prompt carries the result. The gem has one for this: `BackgroundResearchAgent`, which searches the web for the public facts a statement names.

Three class methods add text from the record:

* `context_for(engager)`, to the prompt of every turn.
* `turn_based_guidance(engagement)`, to the prompt of this turn.
* `opening_message_for(engager)`, shown on the page before the user's first message; the model does not write it.

TIP: A model does what the prompt says, not what you meant: a rule the prompt does not say is a rule the model does not have. Give it every fact it needs too, such as today's date through `turn_based_guidance`.

#### Setting the Default Model

When an agent does not name its model with `uses_model`, it uses the application's default model, `claude-opus-5-5`. To use another model by default, set the `DEFAULT_AGENT_MODEL` environment variable: in `.env` in development, and on the server in production.

```bash
# .env
DEFAULT_AGENT_MODEL=claude-sonnet-5
```

To set the default in the code instead, set `config.fusion_agent.default_model`. It overrides `DEFAULT_AGENT_MODEL`.

```ruby
# config/application.rb
config.fusion_agent.default_model = "claude-sonnet-5"
```

The model's provider needs its API key in the environment, such as `ANTHROPIC_API_KEY` for a Claude model; see [Environment Variables](../../guides/source/new_app.md#environment-variables).

#### Shaping the Reply

```ruby
# app/agents/approval_review_agent.rb
class ApprovalReviewAgent < ApplicationAgent
  has_role "You are a finance reviewer"
  has_job "say whether a draft invoice is ready to approve"
  answers_with_schema({ type: "object", required: %w[verdict],
    properties: { verdict: { type: "string", enum: %w[approve revise] } } })
  thinks effort: :low
  caches_prompt ttl: "1h"
  falls_back_to "claude-sonnet-5", on: [ RubyLLM::RateLimitError ]
end
```

* `answers_with_schema` holds the reply to a JSON schema, and `agent_response.parsed` returns it as a Hash.
* `thinks` turns on the provider's extended thinking and `caches_prompt` its prompt cache, each with the provider's own options, `effort:` or `budget:` and `ttl:`. `searches_the_web` turns on its web search, at most 5 searches a turn.
* `falls_back_to` names the models a turn tries when its own fails with one of the errors in `on:`.
* `calls_tools choice:, calls:` says how the model uses tools. `choice:` is `:auto`, `:none`, `:required` or a tool; `calls:` is `:many` or `:one`.
* `limits_concurrency key:` runs every turn of the agent one at a time under that key. Without it, only the turns of one engagement wait for each other.

### Engaging an Agent

A record engages an agent to do a job. The record includes `Fusion::Agent::Engagable`, grants the agent tools over the records it may read, and calls `engage_agent!` with the first message. The record is the engager. What passes between them is an engagement, and each reply from the agent is a turn:

```ruby
# app/agents/summary_agent.rb
class SummaryAgent < ApplicationAgent
  has_role "You are an editor"
  has_job "summarize an invoice in one sentence, from its details and its line items"
  uses_auto_tool :show_invoice
end
```

```ruby
# app/models/invoice.rb
class Invoice < ApplicationRecord
  include Fusion::Agent::Engagable
  provides_agent_tool_crud_access_to :invoices

  def user = Current.user

  def request_summary!
    engage_agent! SummaryAgent, with_message: "Summarize invoice #{id}."
  end
end
```

`provides_agent_tool_crud_access_to :invoices` gives the agent `find_invoices` and `show_invoice`, scoped to what the engager's `user` may see; [Auto CRUD Tools](#auto-crud-tools) has the full grant. `engage_agent!` creates a `Fusion::Agent::Engagement` for the invoice, stores the message, enqueues the turn and returns the engagement. The job asks the model, which reads the invoice through its tool, and stores the reply. When the job has run, the reply is on the engagement:

```ruby
engagement = invoice.last_agent_engagement
engagement.agent_response.content
```

`agent_response` is the agent's newest message, with its text in `content`, or `nil` before the agent's first reply. `agent_output` is that text after the agent's editor, when it has one. To keep what the agent wrote, define `after_agent_turn(engagement)` on the engager; it runs after each reply. `agent_engagements` lists the engager's engagements in order of creation.

To have the reply before the call returns, pass `and_await_response: true`. A turn that fails raises nothing and leaves `agent_response` `nil`, so read it with `&.`. `engage_agent_and_return_agent_output(agent:, with_message:)` does both and returns the text, or `nil`:

```ruby
invoice.engage_agent_and_return_agent_output(agent: SummaryAgent, with_message: "Summarize invoice #{invoice.id}.")
# => "Invoice INV-1041 is a $130.90 USD invoice containing three line items that has been issued and approved."
```

`reply_to_agent!` stores the user's next message and enqueues the next turn. `with:` attaches Active Storage attachments or blobs to a message, on `engage_agent!` too, and the model reads them:

```ruby
engagement.reply_to_agent!("Shorter.")
engagement.reply_to_agent!("Read this too.", with: [ file ])
```

`engage_agent!` takes these options:

| Option | Default | What it does |
|---|---|---|
| `with_message:` | `nil` | The first message. Without it, the engagement is created and no turn starts. |
| `with:` | `[]` | The attachments of the first message. |
| `opening_with_tool_call:` | `nil` | A tool of the agent to run before the model's first reply. |
| `and_await_response:` | `false` | Run the turn in the call and return after the reply. |
| `model:` | `nil` | The model for this engagement, over the agent's `uses_model` and `Fusion::Agent.default_model`. |

An engagement is an engager too, so an agent can engage another agent. `sub_engagement?` is true of the second, and `root_engager` is the application's record at the top.

### Failed Turns

When the agent fails, it will create a `failed_turn`, and you can check for this:

```ruby
# app/models/invoice.rb
class Invoice < ApplicationRecord
  include Fusion::Agent::Engagable

  def request_review!
    engagement = engage_agent!(ApprovalReviewAgent,
      with_message: "Review draft invoice #{number}.", and_await_response: true)

    raise AgentFailure.new(engagement.failed_turn) if engagement.failed?
  end
end
```

A conversation turn that ends with no text fails with `Fusion::Agent::Engagement::EmptyReplyError`.

### Spend

Every request to a provider stores one usage row with its tokens and its price, against a cost center. The cost center is the record the engager's `cost_center` method returns, or else `Fusion::Agent.default_cost_center`, which is the engager itself unless the application sets it. The editor's and researcher's calls count against it too, as does the call that checks a conversation's first reply answered the message. One query gives a record's spend:

```ruby
spend = Fusion::Agent::Engagement.spend_for(invoice)
spend.total_tokens
spend.cost.total   # nil while a row has tokens and no price; see spend.unpriced
```

`Fusion::Agent::Spend.of` takes any relation of engagements. A `Spend` has `tokens`, a `RubyLLM::Tokens`, and `cost`, a `RubyLLM::Cost` in dollars. `unpriced` is the number of requests with tokens and no price yet.

## Tools

An agent can use only the tools it declares.

### Auto CRUD Tools

Grant tools over your models with `provides_agent_tool_crud_access_to` on the engager. Declare the ones the agent uses with `uses_auto_tool`:

```ruby
# app/models/user.rb
class User < ApplicationRecord
  include Fusion::Agent::Conversational
  converses_with AssistantAgent
  provides_agent_tool_crud_access_to :clients, :projects, :invoices, :line_items, :remittances

  def conversation_visible_to?(viewer) = viewer == self
  def conversation_editable_by?(viewer) = viewer == self
  def user = self
end
```

```ruby
# app/agents/assistant_agent.rb
class AssistantAgent < ApplicationAgent
  has_role "You are the assistant for the signed-in user's working session"
  has_job "help the user find records and draft new ones or changes to them"
  uses_auto_tool :find_anything
  uses_auto_tool :find_clients
  uses_auto_tool :show_client
  uses_auto_tool :new_client
  uses_auto_tool :find_projects
  uses_auto_tool :show_project
  uses_auto_tool :find_invoices
  uses_auto_tool :show_invoice
  uses_auto_tool :new_invoice
  uses_auto_tool :edit_invoice
  uses_auto_tool :find_line_items
  uses_auto_tool :new_line_item
  uses_auto_tool :find_remittances
  uses_auto_tool :new_remittance
end
```

The agent has the privileges of the user who engages it. Every tool goes through each model's [policy](../../guides/source/users_and_access_control.md#declaring-a-policy), so the agent finds, reads and drafts only what that user could in the application itself.

For `invoices`, the grant gives the agent:

* `find_invoices` and `show_invoice`, to search and read invoices. The agent sees only the fields the user may read. `find_invoices` matches what [the search bar of the invoices index](../../guides/source/auto_controller.md#searching-the-index) matches, so it finds an invoice by its client's name when the index names the client in `includes:`.
* `new_invoice` and `edit_invoice`, to draft an invoice. The draft has the attributes the invoice's [auto controller](../../guides/source/auto_controller.md#setting-permitted-attributes) permits.

The agent also fills the fields of one child record, such as an invoice's billing contact, when both of these are true:

* `permit:` names the child's fields, such as `billing_contact_attributes: [ :name, :email_address ]`.
* The invoice has a `_form` partial of [your own](../../guides/source/auto_controller.md#replacing-a-partial) that renders those fields. Fusion's form does not render the fields of a child, so the agent is not offered them.

`edit_invoice` fills the child's fields only when the model declares the child with `accepts_nested_attributes_for :billing_contact, update_only: true`. When the agent passes `billing_contact_id` as well, the form shows the contact with that id and ignores the child's fields. The agent does not fill a list of children, such as `line_items_attributes`.

To grant several tools in one line, list them with `uses_auto_tools`:

```ruby
uses_auto_tools :find_invoices, :show_invoice, :new_invoice, :edit_invoice
```

`find_anything` searches every granted resource at once, and returns at most 5 records of each.

The agent never saves a draft. The user sees it as a filled-in form under the conversation, and saves or cancels it, and the agent is told which. For this reason, only a conversational engager can grant `new_` and `edit_`. Any other engager gets `find_` and `show_`.

To grant only some of the tools, pass `only:` with some of `:index`, `:show`, `:new` and `:edit`:

```ruby
provides_agent_tool_crud_access_to :clients, only: [ :index, :show ]
```

To scope one resource's tools another way, pass `scope:`, a lambda run on the engager:

```ruby
provides_agent_tool_crud_access_to :invoices, scope: -> { Invoice.for_user(user) }
```

A grant finds each model as `has_many` would on the engager. To grant a model the name doesn't find, such as `Invoice::LineItem` on `User`, pass `class_name:`:

```ruby
provides_agent_tool_crud_access_to :line_items, class_name: "Invoice::LineItem"
```

#### Auto CRUD Tools Need a Top-Level Auto Controller

Auto CRUD tools draft records through a model's top-level auto controller. If a model has only nested auto controllers, give it a top-level one too. That controller has no parent, so the model must enforce the parent's rules itself:

```ruby
# app/models/approval.rb
class Approval < ApplicationRecord
  belongs_to :invoice
  belongs_to :user, default: -> { Current.user }

  policy visible_to: :member, creatable_by: :admin

  # To support provides_agent_tool_crud_access_to :approvals
  has_auto_controller only: %i[new create], permit: [ :invoice_id, :note ],
    submit_label: "Approve", sidebar: false
  has_nested_auto_controller Invoice,
    parent_scope: ->(invoices) { invoices.draft }, authorized_by_parent: :approvable_by,
    only: %i[new create], permit: [ :note ], submit_label: "Approve"

  validates :invoice, inclusion: { in: ->(_) { Invoice.draft }, message: "must be a draft" }, on: :create

  def name = invoice.number
end
```

Give the model a `name`, or the conversation shows the record's id.

To let the agent only create records, grant `only: [ :new ]`:

```ruby
# app/models/user.rb
provides_agent_tool_crud_access_to :approvals, only: [ :new ]
```

```ruby
# app/agents/assistant_agent.rb
uses_auto_tool :new_approval
```

### Exposing Methods as Tools

If the record tools don't give the agent what it needs, write a custom tool. The simplest custom tool is a method on a model. If a method on a model does not suit the tool, write a standalone tool.

Declare a method of the engager as a tool with `uses_auto_tool`, a description and its parameters. Each parameter is a keyword argument of the method:

```ruby
uses_auto_tool :client_payment_history,
  "List the client's payments, each with its invoice number and how many days after the due date it arrived. " \
  "Use it to judge whether the client usually pays on time.",
  number_of_months: { type: :integer, desc: "How many months of payments to list" }
```

```ruby
# app/models/invoice.rb
def client_payment_history(number_of_months:)
  client.remittances.where(paid_on: number_of_months.months.ago..).map do |remittance|
    { invoice: remittance.invoice.number, days_late: remittance.days_late }
  end
end
```

A parameter given a string is a required string, described by that string. A parameter given a Hash takes `type:` (`:integer`, `:boolean`, `:array`), `required: false`, `desc:` and `enum:`. The model receives the method's return value as JSON. When the method raises `ArgumentError`, `ActiveRecord::RecordInvalid` or `ActiveRecord::RecordNotFound`, the model receives `{ error: … }` and the turn goes on. A value outside `enum:` is answered the same way.

### Standalone Custom Tools

Write a standalone tool when agents with different engagers use the same tool.

A standalone tool is a subclass of `Fusion::Agent::Tool` in `app/agents/tools/`. Declare its description and its parameters. `execute` does the work, and the model receives its return value as JSON. This is the payment history tool from above, as a standalone tool:

```ruby
# app/agents/tools/client_payment_history_tool.rb
class ClientPaymentHistoryTool < Fusion::Agent::Tool
  description "List the client's payments, each with its invoice number and how many days after the due date it arrived. " \
    "Use it to judge whether the client usually pays on time."
  parameter :number_of_months, type: :integer, desc: "How many months of payments to list"

  def execute(number_of_months:)
    engager.client.remittances.where(paid_on: number_of_months.months.ago..).map do |remittance|
      { invoice: remittance.invoice.number, days_late: remittance.days_late }
    end
  end
end
```

To give the tool to an agent, declare it with `uses_tool`:

```ruby
# app/agents/credit_check_agent.rb
class CreditCheckAgent < ApplicationAgent
  has_role "You are a credit controller"
  has_job "say whether the client should be given more credit"
  uses_tool ClientPaymentHistoryTool
end
```

In `execute`, `engager` is the record that engaged the agent.

### Offering the Record Tools over MCP

A user can connect an assistant of their own, such as Claude, to the record tools of an agent. The application serves each agent's tools over the [Model Context Protocol](https://modelcontextprotocol.io) (MCP), at an endpoint of the agent's own. The user signs the client in with OAuth, on a page of the application, and gives it no password or token.

An agent has no endpoint until its class declares one, with the roles whose users may connect a client:

```ruby
# app/agents/assistant_agent.rb
class AssistantAgent < ApplicationAgent
  offers_record_tools_over_mcp to: :member
end

# app/agents/issue_triage_agent.rb
class IssueTriageAgent < ApplicationAgent
  offers_record_tools_over_mcp "Find and triage issues", to: %i[ manager auditor ]
end
```

`to:` takes one role or several. A user may connect when `has_role?` is true for one of them, so a role above a named role may connect too. `to: :anyone` lets every signed-in user connect. The text is optional. It says what the agent is for, on the Connected apps page, on the page where the user connects a client, and in what the client is told about the server.

The roles are for MCP alone. Who may talk to the agent in the application is still decided by `conversation_visible_to?` and `conversation_editable_by?` on the record that engages it. An agent can be open to every user in the application and to managers alone over MCP.

The endpoint's address comes from the agent's class name. `AssistantAgent` is served at `/agent/mcp/assistant`, `IssueTriageAgent` at `/agent/mcp/issue-triage`, and `Billing::InvoiceAgent` at `/agent/mcp/billing-invoice`.

The tools run as the user who signed the client in, so `User` must provide every auto CRUD tool the agent declares, as it does for a [general conversation](#adding-a-general-conversation). An agent whose tools another record provides cannot be offered.

The endpoints need two more things in the application:

* [Access tokens](../../guides/source/auto_controller.md#signing-in-with-an-access-token), because an endpoint accepts one too. To add them, run `bin/rails generate fusion_user_access_token`.
* The tables that the sign-in is kept in. To add them, run:

```bash
bin/rails fusion_agent:oauth
bin/rails db:migrate
```

Then link to the Connected apps page from the menu under the user's picture. The page tells a user how to connect a client to each agent their role allows, and lets them disconnect one:

```erb
<%# app/views/layouts/navbar/_user.html.erb %>
<li><%= link_to "Connected apps", oauth_authorized_applications_path %></li>
```

#### Signing a Client In

The user gives the client the URL of the agent's endpoint, and nothing else. In Claude, the user adds a custom connector with that URL. In Claude Code:

```bash
claude mcp add --transport http invoicing-assistant https://invoicing.example.com/agent/mcp/assistant
```

The Connected apps page shows the user each agent's URL and commands, with the steps for Claude, Claude Code, ChatGPT and Codex. It lists only clients that sign in by a client ID metadata document, because the application accepts no other way.

The client opens the application in the user's browser. The user signs in if they are not signed in, and the application asks whether to connect the client. The page names the client and the agent, says what the client can and cannot do, and shows the address the browser returns to. When the user clicks **Connect**, the client receives a token and can use the agent's tools as that user. Only a user who holds one of the agent's roles can connect a client to it.

Each connection is to one agent. To use a second agent, the user adds its URL to the client as another server, and connects that too.

The sign-in is [Doorkeeper](https://github.com/doorkeeper-gem/doorkeeper)'s, and fusion-agent configures it, so the application has no Doorkeeper initializer of its own. The configuration follows the [MCP authorization specification](https://modelcontextprotocol.io/specification/2025-11-25/basic/authorization):

* A client names itself by the URL of its client ID metadata document. Nobody registers a client, and the application has no page that lists them all.
* A client proves each sign-in with PKCE.
* A token lasts one hour, and the client renews it without the user.
* A token is issued for one agent's URL, and an endpoint accepts no token issued for another.
* The application must be served over HTTPS. A client on the user's own machine, such as Claude Code, receives its sign-in at `localhost`.

#### Signing In with an Access Token

A client that cannot sign in with OAuth, such as a script, sends one of the user's access tokens in every request as `Authorization: Bearer <token>`. A Read token is enough, because no tool changes a record. The token works at the endpoint of every agent the user's role allows. In Claude Code:

```bash
claude mcp add --transport http invoicing-assistant https://invoicing.example.com/agent/mcp/assistant \
  --header "Authorization: Bearer <token>"
```

#### What a Client Is Offered

The client is offered every [auto CRUD tool](#auto-crud-tools) the agent declares, and no custom tool. Each tool runs as the user who signed the client in, through each model's policy, as it does in a conversation. A user who holds none of the agent's roles gets a 403 response, and a request with no valid token gets a 401 response that tells the client where to sign in. An address that names no agent, or an agent that does not offer its tools, gets a 404 response.

Each record that `find_invoices` and `show_invoice` return has a `url`, the address of the invoice's page in the application, so the client can link the user to it. A record with no page of its own has no `url`.

The client has no conversation to show a form in, so `new_invoice` and `edit_invoice` return a link instead. The link opens the invoice's own form in the application, filled in with the draft. The user opens it, signs in if they are not signed in, and saves the form or leaves it. A client never saves a record.

The draft travels in the link's address, and a web server refuses a long address. A draft whose address is over 8,000 bytes is refused, and the client is told to leave out the longest text for the user to add. The same limit applies to a form the agent drafts in a conversation.

#### Disconnecting a Client

To stop a client they signed in, the user opens the Connected apps page and clicks **Disconnect** beside it. The page names the agents the client is connected to, and the client is disconnected from all of them. Its tokens stop working at once. To stop a client that has an access token, the user revokes the token. A deactivated user's clients are refused.

## Conversations

A conversation is a multi-turn engagement driven by a user. A general conversation is attached to the user and driven from the session. A context-specific conversation is attached to a specific record, such as a story, and driven from that record's page.

### Adding a General Conversation

Run the generator, and name each resource the agent may use:

```bash
$ bin/rails generate fusion_agent:session_chat clients projects invoices
```

The user opens the conversation from a button in the navbar. It is at `/session`, with a page of past conversations. The provider's key must be in the environment, such as `ANTHROPIC_API_KEY` for a Claude model; see [Environment Variables](../../guides/source/new_app.md#environment-variables).

The generator writes `AssistantAgent` in `app/agents/assistant_agent.rb`, and attaches the conversation to `User`:

```ruby
# app/models/user.rb
class User < ApplicationRecord
  include Fusion::Agent::Conversational
  converses_with AssistantAgent
  provides_agent_tool_crud_access_to :clients, :projects, :invoices

  def conversation_visible_to?(viewer) = viewer == self
  def conversation_editable_by?(viewer) = viewer == self
  def user = self
end
```

Only the user may read and reply to their own conversation, so `User` defines `conversation_visible_to?` and `conversation_editable_by?`. To give the agent another resource, add it to `provides_agent_tool_crud_access_to` and declare its tools on `AssistantAgent`; see [Auto CRUD Tools](#auto-crud-tools).

### Attaching a Conversation to a Record

Include `Fusion::Agent::Conversational` in the model, and name its agent with `converses_with`. `start_conversation!` starts the conversation, or returns the one already started:

```ruby
# app/models/story.rb
class Story < ApplicationRecord
  include Fusion::Agent::Conversational
  converses_with StoryWritingAgent
  after_create_commit :start_conversation!

  def after_agent_turn(engagement)
    update!(body: engagement.agent_output)
  end
end
```

Add a `_conversation` partial to the model's views, with the record and `engagement:` as locals:

```erb
<%# app/views/stories/_conversation.html.erb %>
<%# locals: (story:, engagement: story.conversation) %>
<%= tag.div id: (dom_id(engagement, :conversation) if engagement), class: "flex flex-col min-h-0 grow" do %>
  <%= render "fusion/agent/engagements/messages", engagement: engagement %>
<% end %>
```

Render the engagement partial on the record's page. It shows the conversation and the reply form, and each reply appears without a reload:

```erb
<%= render "fusion/agent/engagements/engagement", engagement: @story.conversation %>
```

The conversation takes its corners from the theme, as Fusion's other components do. The reply form and the user's messages follow `--radius-field`, and a proposed change and a failed turn follow `--radius-box`; see [Styling the Application](../../guides/source/new_app.md#styling-the-application).

On a wide screen the conversation is as tall as the window. A proposed form takes at most 70% of that height and scrolls when it is longer, so the conversation and the reply form stay in view. A form that arrives while another is waiting is scrolled into view.

Whoever the record's policy lets see it may read its conversation, and whoever the policy lets edit it may reply. To decide otherwise, define `conversation_visible_to?(viewer)` and `conversation_editable_by?(viewer)` on the model.

`Conversational` also gives the record `conversations`, every conversation it has had, and `turns_taken`, `expected_turns` and `turns_remaining`, counted against the agent's `expects_turns`.

### Showing That an Agent Is Working

`agents_working?` is true while the agent owes the user a reply. Meanwhile, `engagement.current_activity` says what the agent is doing:

* `:thinking` after the user's message.
* `:researching` while a tool call has no result.
* `:drafting` while an agent that this agent engaged to write has not replied.
* `:polishing` while that writer's editor has not replied.

It is `nil` after a failed turn, and after 3 minutes with no reply.

`agent_activity_message(activity, "story")` turns the activity into a sentence, such as "Drafting your story…". `agent_activity_label(activity)` gives the short form, such as "Drafting…".

`fusion_agent:install` adds three classes to `app/assets/tailwind/application.css` that time a working state:

* `working-overlay` waits a quarter of a second before it fades in, so a quick turn never shows it.
* `working-late` fades in after 18 seconds, for a message that the turn is taking a while.
* `working-pulse` pulses while the agent works.

While the agent is working, hide any button that acts on what it is writing, such as Publish:

```erb
<% if story.agents_working? %>
  <div class="working-overlay">
    <p class="text-lg"><%= agent_activity_message(story.conversation.current_activity, "story") %></p>
    <p class="working-late text-sm text-base-content/60">Still working on it.</p>
  </div>
<% else %>
  <%= button "Publish", url: story_publications_path(story), method: :post, variant: :primary %>
<% end %>
```

### Watching a Reply Arrive

A conversation shows the agent's reply as the model writes it. The words appear where the working indicator was, formatted as the reply will be, and the saved reply takes their place when the model has finished. Every pane that renders `fusion/agent/engagements/messages` does this, with nothing to set up.

Only a person's conversation shows its reply this way. An agent that a record engages outside a conversation, such as a writer or its editor, replies whole. So does an agent that declares `answers_with_schema`, because its answer is JSON.

The words on the page are not stored until the reply is saved. Until then `agents_working?` stays true and `agent_response` does not return the reply, so a button that is hidden while the agent works stays hidden while its reply arrives.

Fusion formats the words so far with `Fusion::Agent.markdown_renderer`, up to ten times a second. A renderer of your own is given unfinished text, such as half a mention. If it raises, Fusion reports the error and shows no more of that reply until it is saved.

The provider decides how a reply is sent. Some models send the reply that follows a tool call in one piece, and that reply appears whole. Claude Opus 5.5 does this, and Claude Opus 5 and Claude Haiku 5.5 do not.

### Dictating a Reply

A person can speak a reply instead of typing it. Dictation is off until the application names a transcription model, because each dictation is paid for. Name the model in `config/initializers/fusion_agent.rb`, and set its provider's key in `config/initializers/ruby_llm.rb`:

```ruby
# config/initializers/fusion_agent.rb
Fusion::Agent.dictation_model = "scribe_v2_realtime"
```

```ruby
# config/initializers/ruby_llm.rb
config.elevenlabs_api_key = ENV.fetch("ELEVENLABS_API_KEY", nil)
```

The reply form then has a microphone button. The person holds the button, or holds the Space bar, and speaks. While the microphone is open, the reply form is marked "Listening", the bars beside the mark move with the microphone's level, and a short tone sounds as it opens and as it closes. The text is put in the reply form at the caret. Nothing is sent: the person reads the text, corrects it and sends it as they would a typed reply.

The model decides when the text arrives:

* A realtime model, whose name ends in `_realtime`, writes the words as they are spoken. The browser streams the microphone to the provider itself, over a socket. The provider's key stays on the server: the browser is given an address that works once. A realtime model must be ElevenLabs', such as `scribe_v2_realtime`.
* Any other transcription model in RubyLLM's catalogue, such as ElevenLabs' `scribe_v2`, writes the text when the person lets go. The recording goes to the provider through the application, with the model's own provider's key.

A realtime model needs the application's content security policy to allow the socket. A new application's policy lets the browser connect over HTTPS, which does not cover a socket. Name the provider's address in `config/initializers/content_security_policy.rb`:

```ruby
policy.connect_src :self, :https, "wss://api.elevenlabs.io"
```

Without that line the browser refuses the socket, and the reply form says the dictation could not be transcribed.

The Space bar keeps its other uses:

* In the reply form, a tap types a space. Holding the key for a quarter of a second starts the dictation, and takes back the space the key typed.
* In any other field, and on a button or a link, the Space bar does what it did before.
* Anywhere else on the page, holding the Space bar starts the dictation the same way.

A tap never opens the microphone. The microphone button opens it at once.

The browser asks for the microphone the first time. A page must be served over HTTPS, or from `localhost`, for the browser to allow it; where the browser cannot record, the reply form shows no microphone. The recording is not kept. A recording larger than 10 MB is refused, and the provider ends a realtime dictation after five minutes.

Whoever may reply to the conversation may dictate into it. A dictation stores one usage row, with the seconds of audio and their price, owned by the conversation's cost center. A realtime provider tells the application nothing of what a dictation used, so the seconds of a realtime dictation are the ones the browser reports having sent. The row belongs to no engagement, so `Fusion::Agent::Engagement.spend_for` leaves it out. Read it from RubyLLM's usage rows:

```ruby
RubyLLM::ActiveRecord::Usage.where(owner: workspace, operation: "transcription").sum(:total_cost)
```

To test a page that dictates, see [Scripting a Dictation](../../guides/source/testing.md#scripting-a-dictation).

### Concluding a Conversation

A conversation ends when a party concludes it. `conclude!(summary: nil)` records a `Fusion::Agent::Engagement::Conclusion`, and `concluded?` is then true. An agent that declares `expects_turns` is concluded two replies after that number: `expects_turns 5` concludes after reply 7. A concluded conversation shows no reply form. `reply_to_agent!` removes the conclusion, and the conversation goes on.

## Analyses

An analysis is an engagement over a file that answers with structured data: a photo, a document, a recording.

### Analyzing a File

Attach the file to the first message and declare the answer's schema on the agent. The default model reads images and PDFs. `and_await_response: true` waits for the answer, so call `engage_agent!` with it from a job, not from a request:

```ruby
# app/agents/supplier_invoice_reading_agent.rb
class SupplierInvoiceReadingAgent < ApplicationAgent
  has_role "You are an accounts payable clerk"
  has_job "read the supplier's invoice in the photo"
  answers_with_schema({ type: "object", required: %w[supplier number total],
    properties: { supplier: { type: "string" }, number: { type: "string" }, total: { type: "string" } } })
end
```

```ruby
# app/models/supplier_invoice.rb
class SupplierInvoice < ApplicationRecord
  include Fusion::Agent::Engagable
  has_one_attached :scan

  def read_scan
    engagement = engage_agent!(SupplierInvoiceReadingAgent, with_message: "Read this invoice.",
      with: [ scan ], and_await_response: true)
    engagement.agent_response&.parsed
  end
end
```

```ruby
supplier_invoice.read_scan
# => { "supplier" => "Acme Paper Co.", "number" => "AP-2207", "total" => "412.50 USD" }
```

A failed turn leaves `parsed` `nil`; see [Failed Turns](#failed-turns).

### Analyzing a Video

To analyze a video, subclass `Fusion::Agent::VideoAnalysisAgent`. The agent takes a recording, answers with structured data, and can pin a screenshot to each moment it names. It needs `ffmpeg` and `ffprobe` on the `PATH`, and `GEMINI_API_KEY` in the environment, since its default model is Gemini's. In the schema, name each moment to pin `screenshot_at_seconds`:

```ruby
# app/agents/recording_analysis_agent.rb
class RecordingAnalysisAgent < Fusion::Agent::VideoAnalysisAgent
  has_role "You describe screen recordings"
  has_job "list each scene of the recording"
  answers_with_schema({ type: "object", properties: { scenes: { type: "array", items: { type: "object",
    properties: { title: { type: "string" }, screenshot_at_seconds: { type: [ "number", "null" ] } } } } } })
end
```

```ruby
# app/models/recording.rb
class Recording < ApplicationRecord
  include Fusion::Agent::VideoAnalyzable
  has_one_attached :video
  has_many_attached :screenshots

  def analyze_recording
    analysis = analyze_video!(RecordingAnalysisAgent, video:, pinning_screenshots_to: screenshots)
    analysis.agent_response&.parsed
  end
end
```

`analyze_video!` returns after the reply, so call it in a job. It uploads a copy of the recording to the provider, at one frame a second with mono audio. It does not upload the same recording twice while the provider still has it. After the reply, `analyze_video!` cuts a frame from the full recording at each `screenshot_at_seconds` in it, and attaches the frames to `pinning_screenshots_to:`. The analysis is an engagement, so its spend is read like any other; see [Spend](#spend).
