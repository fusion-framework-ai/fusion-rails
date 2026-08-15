# fusion-agent

The Fusion agent layer: conversational engagements, agent personas,
auto-controller-backed tools, change proposals, video analysis, and a token-spend
ledger — as an opt-in sibling of fusion-rails, from the same repository at the
same revision.

The whole app surface of a session-level assistant chat:

```ruby
class User < ApplicationRecord
  include Fusion::Agent::Conversational
  converses_with Agents::SessionAgent
  provides_agent_tool_crud_access_to :people, :organizations, :projects

  # Record policy is administration; chats are not — a user's conversations
  # are theirs alone.
  def conversation_visible_to?(viewer) = viewer == self
  def conversation_editable_by?(viewer) = viewer == self

  # The engager-seam contract (Fusion::Agent.default_tool_scope scopes tools
  # to engager.user).
  def user = self
end
```

plus one persona (and Active Storage, which the installer brings if the app
lacks it — message attachments ride it):

```ruby
class Agents::SessionAgent < Fusion::Agent::Base
  has_role "You are the assistant for the signed-in user's working session"
  has_job "help the user find records and draft new ones or changes to them"

  uses_auto_tool :find_anything
  uses_auto_tool :find_people
  uses_auto_tool :new_person
end
```

Everything else — turn execution, the chat UI and its broadcasts, pre-filled form
proposals only the human can submit, failure retries, conclusions, spend
recording — ships with the gem, Active Storage-style: present in the host's
runtime, absent from its tree. The host's model folder holds only its own
personas (`app/models/agents/`).

## Install

Both gems come from the same GitHub repository, at the same revision:

```ruby
# Gemfile
fusion_source = { github: "delivery-framework/fusion-rails", branch: "main" }
gem "fusion-rails", **fusion_source
gem "fusion-agent", **fusion_source
```

```
bin/rails fusion_agent:install       # migration, initializers, roster, safelist, skills
bin/rails db:migrate db:seed
bin/rails generate fusion_agent:session_chat people organizations   # the user chat, granted its resources
```

Set `ANTHROPIC_API_KEY` (and/or `OPENAI_API_KEY`; `GEMINI_API_KEY` for video
analysis). A key must be present by the time a conversation is opened — ruby_llm
resolves the provider when the engagement row is created, not when the first
turn generates.

## The shape

| You declare | You get |
|---|---|
| `include Fusion::Agent::Engagable` | `engage_agent!(AgentClass, with_message: …)` → an `Engagement` in the ledger |
| `include Fusion::Agent::Conversational` | the above, plus a broadcast chat pane, `start_conversation!`, tool grants |
| `include Fusion::Agent::VideoAnalyzable` | `analyze_video!(AgentClass, video: …)` → a `VideoAnalysis` in the ledger |
| a `Fusion::Agent::Base` subclass | the persona: role, job, tools, budgets, editor/researcher pipelines |

The seams an app implements are declarations too: `Fusion::Agent.default_tool_scope`
(what an unscoped grant reaches — fusion-policy's `for_user` by convention),
`default_cost_center`, `record_reference` / `markdown_renderer` / `phrase_renderer`
(what record names and message text render as — wire `fusion_mention` for clickable
chips), and per-engager overrides like `cost_center` and `after_agent_turn`. The
records carry no tenancy; a tenanted host mixes its concern in through the
`:fusion_agent_record` / `:fusion_agent_job` load hooks.

The full guide: [guides/agent.md](guides/agent.md) — call-sites first, then every
seam, then the machinery.

## Developing

```
cd fusion-agent
bundle install
bundle exec rake test    # boots ActiveRecord against local PostgreSQL
```
