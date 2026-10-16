# Agents

In Fusion, a model declares its agents the way it declares its policies and its controllers. Fusion builds the tools over the records the user may see, the conversation on the record's page, and a stored history of every exchange with what it cost.

--------------------------------------------------------------------------------

## Engagements

An engagement is an agent doing a job for a record. The record engages the agent with a message, the agent replies in a turn, and the record keeps what it needs from the reply.

### Declaring an Agent

An agent is a subclass of `Fusion::Agent::Base` in `app/models/agents/`. Its declarations write the system prompt, choose the model and shape the reply:

```ruby
# app/models/agents/dunning_letter_agent.rb
class Agents::DunningLetterAgent < Fusion::Agent::Base
  has_role "You are a credit controller"
  has_job "write the reminder letter for an overdue invoice"
  additionally "Quote the invoice number, the amount due and the due date."
  expects_output "ONLY the finished letter, in markdown, with no preamble."
  uses_model "claude-opus-5"
  writes_at_most 32_000
  output_edited_by Agents::HouseStyleEditorAgent
end
```

* `has_role` and `has_job` open the system prompt: the role as given, then "Your job is to" and the job. `additionally` adds instructions. `expects_output` says the form of the reply, after "You must output:".
* `uses_model` names the model. An engagement's `model:` option comes first, then `uses_model`, then `Fusion::Agent.default_model`, which is `claude-opus-5` unless the application sets `DEFAULT_AGENT_MODEL`.
* `writes_at_most` caps the tokens a turn writes. The model's thinking counts against it, so set it well above the reply you ask for.
* `expects_turns` says how many replies the agent expects to need, for the progress shown on the page and for concluding.
* `output_edited_by` names an agent that edits every reply: `agent_output` is the edited text, and `agent_response` the text before it. The editor is an agent of your own whose job is to return the text it is given, edited. `briefed_by` names an agent that researches the first message, in a background job before the first turn; every later turn's prompt carries the result. The gem has one for this: `BackgroundResearchAgent`, which searches the web for the public facts a statement names.

Three class methods add text from the record:

* `context_for(engager)`, to the prompt of every turn.
* `turn_based_guidance(engagement)`, to the prompt of this turn.
* `opening_message_for(engager)`, shown on the page before the user's first message; the model does not write it.

#### Shaping the Reply

```ruby
# app/models/agents/approval_review_agent.rb
class Agents::ApprovalReviewAgent < Fusion::Agent::Base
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
# app/models/agents/summary_agent.rb
class Agents::SummaryAgent < Fusion::Agent::Base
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
    engage_agent! Agents::SummaryAgent, with_message: "Summarize invoice #{id}."
  end
end
```

`provides_agent_tool_crud_access_to :invoices` gives the agent `find_invoices` and `show_invoice`, scoped to what the engager's `user` may see; [Tools for the Records of the Application](#tools-for-the-records-of-the-application) has the full grant. `engage_agent!` creates a `Fusion::Agent::Engagement` for the invoice, stores the message, enqueues the turn and returns the engagement. The job asks the model, which reads the invoice through its tool, and stores the reply. When the job has run, the reply is on the engagement:

```ruby
engagement = invoice.last_agent_engagement
engagement.agent_response.content
```

`agent_response` is the agent's newest message, with its text in `content`, or `nil` before the agent's first reply. `agent_output` is that text after the agent's editor, when it has one. To keep what the agent wrote, define `after_agent_turn(engagement)` on the engager; it runs after each reply. `agent_engagements` lists the engager's engagements in order of creation.

To have the reply before the call returns, pass `and_await_response: true`. A turn that fails raises nothing and leaves `agent_response` `nil`, so read it with `&.`. `engage_agent_and_return_agent_output(agent:, with_message:)` does both and returns the text, or `nil`:

```ruby
invoice.engage_agent_and_return_agent_output(agent: Agents::SummaryAgent, with_message: "Summarize invoice #{invoice.id}.")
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

### Giving an Agent Tools

The model can use only the tools the agent declares. Most of them come from the application's records: `provides_agent_tool_crud_access_to`, on the engager, grants tools over the resources it names, scoped to what the engager's `user` may see. The agent declares the ones it uses with `uses_auto_tool`:

```ruby
# app/models/invoice.rb
class Invoice < ApplicationRecord
  include Fusion::Agent::Engagable
  provides_agent_tool_crud_access_to :invoices, :line_items, :remittances

  def user = Current.user
end
```

```ruby
# app/models/agents/balance_agent.rb
class Agents::BalanceAgent < Fusion::Agent::Base
  has_role "You are a credit controller"
  has_job "explain what is still owed on the invoice, from its line items and the payments against it"
  uses_auto_tool :show_invoice
  uses_auto_tool :find_line_items
  uses_auto_tool :find_remittances
end
```

An engager gets `find_` and `show_` tools for each resource. A conversational engager also gets `new_` and `edit_`, which propose a filled-in form for the user to submit; see [Tools for the Records of the Application](#tools-for-the-records-of-the-application).

A method of the engager can be a tool too, for a fact the record tools don't give. Declare it with a description and its parameters, each a keyword argument of the method:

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

#### Writing a Custom Tool

The simplest tool is a method on a model, declared with `uses_auto_tool`. The method already has the record, so the tool needs no other code.

If a method on a model does not suit the tool, write a standalone tool. For example, write one when agents with different engagers use the same tool.

A standalone tool is a subclass of `Fusion::Agent::Tool`. Declare its description and its parameters. `execute` does the work, and the model receives its return value as JSON. This is the payment history tool from above, as a standalone tool:

```ruby
# app/models/agents/client_payment_history_tool.rb
class Agents::ClientPaymentHistoryTool < Fusion::Agent::Tool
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
# app/models/agents/credit_check_agent.rb
class Agents::CreditCheckAgent < Fusion::Agent::Base
  has_role "You are a credit controller"
  has_job "say whether the client should be given more credit"
  uses_tool Agents::ClientPaymentHistoryTool
end
```

In `execute`, `engager` is the record that engaged the agent.

### Failed Turns

A turn that raises is not retried. The engagement records a `Fusion::Agent::Engagement::Failure`, with `error_class` and `error_message`, and the conversation shows it with a Try again button. `failed_turn` is the failure of the newest turn, or `nil` after a reply or a retry; `Failure#retry!` enqueues the turn again. A turn of a conversation that ends with no text fails with `Fusion::Agent::Engagement::EmptyReplyError`.

### Spend

Every request to a provider stores one usage row with its tokens and its price, against a cost center. The cost center is the record the engager's `cost_center` method returns, or else `Fusion::Agent.default_cost_center`, which is the engager itself unless the application sets it. The editor's and researcher's calls count against it too, as does the call that checks a conversation's first reply answered the message. One query gives a record's spend:

```ruby
spend = Fusion::Agent::Engagement.spend_for(invoice)
spend.total_tokens
spend.cost.total   # nil while a row has tokens and no price; see spend.unpriced
```

`Fusion::Agent::Spend.of` takes any relation of engagements. A `Spend` has `tokens`, a `RubyLLM::Tokens`, and `cost`, a `RubyLLM::Cost` in dollars. `unpriced` is the number of requests with tokens and no price yet.

## Conversations

A conversation is an engagement with a person in it, shown on the record's page.

### Conversing with an Agent on a Record's Page

`Fusion::Agent::Conversational` gives a record a conversation with one agent. `converses_with` names the agent, `provides_agent_tool_crud_access_to` grants it tools over the records named, and `after_agent_turn` is where the record keeps what the agent wrote:

```ruby
# app/models/invoice.rb
class Invoice < ApplicationRecord
  include Fusion::Agent::Conversational

  converses_with Agents::CollectionsAgent
  provides_agent_tool_crud_access_to :invoices
  after_create_commit :start_conversation!

  def user = Current.user

  def after_agent_turn(engagement)
    update!(collection_note: engagement.agent_output)
  end
end
```

The record needs one partial, `app/views/invoices/_conversation.html.erb`, with two locals: the record, as `invoice:`, and `engagement:`. The engagement partial that renders it subscribes the page to the record's Turbo stream, so each reply appears without a reload:

```erb
<%# app/views/invoices/_conversation.html.erb %>
<%# locals: (invoice:, engagement: invoice.conversation) %>
<%= tag.div id: (dom_id(engagement, :conversation) if engagement), class: "flex flex-col min-h-0 grow" do %>
  <%= render "fusion/agent/engagements/messages", engagement: engagement,
        opening_message: engagement&.agent_class&.opening_message_for(invoice) %>
<% end %>
```

To put the conversation and its reply form on a page:

```erb
<%= render "fusion/agent/engagements/engagement", engagement: @invoice.conversation %>
```

`Conversational` gives the record:

* `start_conversation!`, which returns the current conversation or starts one.
* `conversation`, the newest, and `conversations`, all of them.
* `agents_working?`, true while the agent owes a reply.
* `turns_taken`, `expected_turns` and `turns_remaining`, against the agent's `expects_turns`.

Whoever the record's policy lets see it may read the conversation, and whoever it lets edit it may reply. To decide otherwise, define `conversation_visible_to?(user)` and `conversation_editable_by?(user)` on the record. The partial is `_conversation` under the record's views; `conversation_partial(engagement)` names another, with its locals.

While a turn is due, `engagement.current_activity` says what is happening:

* `:thinking` after the user's message.
* `:researching` while a tool call has no result.
* `:drafting` while an agent this engagement engaged has not replied, and `:polishing` while its editor has not.

It is `nil` after a failed turn, and after 3 minutes with no reply. The partial `fusion/agent/engagements/progress` shows the turns that remain.

### Tools for the Records of the Application

`provides_agent_tool_crud_access_to`, on an engager, makes tools over the resources it names, scoped to what the record's `user` may see by the models' [policies](../../guides/source/users_and_access_control.md#declaring-a-policy). The agent declares the ones it uses:

```ruby
# app/models/user.rb
class User < ApplicationRecord
  include Fusion::Agent::Conversational
  converses_with Agents::SessionAgent
  provides_agent_tool_crud_access_to :invoices

  def conversation_visible_to?(viewer) = viewer == self
  def conversation_editable_by?(viewer) = viewer == self
  def user = self
end
```

```ruby
# app/models/agents/session_agent.rb
class Agents::SessionAgent < Fusion::Agent::Base
  has_role "You are the assistant for the signed-in user's working session"
  has_job "help the user find records and draft new ones or changes to them"
  uses_auto_tool :find_anything
  uses_auto_tool :find_invoices
  uses_auto_tool :show_invoice
  uses_auto_tool :new_invoice
  uses_auto_tool :edit_invoice
end
```

For `invoices` the grant makes `find_invoices`, `show_invoice`, `new_invoice` and `edit_invoice`, and `find_anything`, which searches every granted resource and returns at most 5 records of each. `only:` limits a grant to some of `:index`, `:show`, `:new` and `:edit`. The two proposal tools put a form in a conversation, so an engager that isn't conversational grants only `:index` and `:show`. `scope:`, on a grant of one resource, is a lambda evaluated on the conversational record (`User` here), in place of `Fusion::Agent.default_tool_scope`: `scope: -> { Invoice.for_user(user) }`. The tools return only the fields the user may read; `new_invoice` and `edit_invoice` take the attributes the model's [auto controller](../../guides/source/auto_controller.md#setting-permitted-attributes) permits.

`new_invoice` and `edit_invoice` save nothing. Each creates a `Fusion::Agent::Engagement::ChangeProposal`, which the page shows as the record's form under the conversation, filled in. When the user submits it, the agent hears "I saved" and the record's name. When the user cancels it, the agent hears "Cancel that". Another message from the user withdraws the proposal.

### Concluding a Conversation

A conversation ends when a party concludes it. `conclude!(summary: nil)` records a `Fusion::Agent::Engagement::Conclusion`, and `concluded?` is then true. An agent that declares `expects_turns` is concluded two replies after that number: `expects_turns 5` concludes after reply 7. A concluded conversation shows no reply form. `reply_to_agent!` removes the conclusion, and the conversation goes on.

### The Session Chat

One generator gives the signed-in user a conversation on `User` with the record tools. The assistant finds the records of the application and drafts new ones. Each argument is a resource, the plural name of a model:

```bash
$ bin/rails generate fusion_agent:session_chat invoices
```

The chat is at `/session`, behind a button in the navbar, with a page of past conversations. The assistant answers from the records the user may see, and names each one as a link.

Asked to draft a record, the assistant proposes it as a filled-in form under the conversation. The user submits it. The assistant never saves anything itself.

The generator writes the agent, `app/models/agents/session_agent.rb`, and grants the resources on `User`. To give the assistant more of the application, grant the resource on `User` and declare its tools on the agent. The provider's key must be in the environment, `ANTHROPIC_API_KEY` for a Claude model; see [Environment Variables](../../guides/source/new_app.md#environment-variables).

### Proposing the Form of a Nested Model

`new_` tools propose the form of a model's top-level auto controller. A model whose pages are nested under a parent, such as the approval of an invoice, has no top-level form, so it declares a second auto controller for the agent, left out of the sidebar:

```ruby
# app/models/approval.rb
class Approval < ApplicationRecord
  belongs_to :invoice
  belongs_to :user, default: -> { Current.user }

  policy visible_to: :member, creatable_by: :admin

  has_nested_auto_controller Invoice,
    parent_scope: ->(invoices) { invoices.draft }, authorized_by_parent: :approvable_by,
    only: %i[new create], permit: [ :note ], submit_label: "Approve"
  has_auto_controller only: %i[new create], permit: [ :invoice_id, :note ],
    submit_label: "Approve", sidebar: false

  validates :invoice, inclusion: { in: ->(_) { Invoice.draft }, message: "must be a draft" }, on: :create

  def name = invoice.number
end
```

The nested controller approves only a draft invoice, and only for a user the invoice's policy lets approve. The top-level controller has no parent, so the model makes the same checks: the policy lets only an administrator create an approval, and the validation accepts only a draft invoice. `Approval` defines `name` because a model without a `name`, `title`, `label` or `email_address` is named by its id in the conversation.

Grant the model on `User` with `only: [ :new ]`, and declare the tool on the agent. The tool takes the attributes the top-level controller permits, so the assistant fills in the invoice. `Issuance` has a top-level auto controller in the same way:

```ruby
# app/models/user.rb
provides_agent_tool_crud_access_to :approvals, :issuances, only: [ :new ]
```

```ruby
# app/models/agents/session_agent.rb
uses_auto_tool :new_approval
uses_auto_tool :new_issuance
```

## Analyses

An analysis is an engagement over a file that answers with structured data: a photo, a document, a recording.

### Analyzing a File

Attach the file to the first message and declare the answer's schema on the agent. The default model reads images and PDFs. `and_await_response: true` waits for the answer, so call `engage_agent!` with it from a job, not from a request:

```ruby
# app/models/agents/supplier_invoice_reading_agent.rb
class Agents::SupplierInvoiceReadingAgent < Fusion::Agent::Base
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
    engagement = engage_agent!(Agents::SupplierInvoiceReadingAgent, with_message: "Read this invoice.",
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
# app/models/agents/recording_analysis_agent.rb
class Agents::RecordingAnalysisAgent < Fusion::Agent::VideoAnalysisAgent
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
    analysis = analyze_video!(Agents::RecordingAnalysisAgent, video:, pinning_screenshots_to: screenshots)
    analysis.agent_response&.parsed
  end
end
```

`analyze_video!` returns after the reply, so call it in a job. It uploads a copy of the recording to the provider, at one frame a second with mono audio. It does not upload the same recording twice while the provider still has it. After the reply, `analyze_video!` cuts a frame from the full recording at each `screenshot_at_seconds` in it, and attaches the frames to `pinning_screenshots_to:`. The analysis is an engagement, so its spend is read like any other; see [Spend](#spend).
