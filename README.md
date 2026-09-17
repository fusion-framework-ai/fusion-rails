# fusion-rails

The Fusion platform for Rails, as one gem.

## Getting started

You need Ruby 4.0 or newer, a running PostgreSQL, and a GitHub account that can
read `delivery-framework/fusion-rails`.

**1. Install the CLI** from a checkout:

```
git clone https://github.com/delivery-framework/fusion-rails.git
cd fusion-rails
bundle install
bundle exec rake install
```

`fusion -v` names the commit it was built from. To update, pull and run
`bundle exec rake install` again.

**2. Create the app:**

```
fusion new myapp
```

The app's Gemfile takes fusion-rails from the same GitHub repository.

That produces a complete Rails 8.1+ application: PostgreSQL, Tailwind, authentication,
the Solid trio, and every Fusion capability installed and migrated — plus the Claude
Code skill that carries the house conventions into the new app. No domain models are
generated.

An existing app adopts the platform with one line and one generator:

```ruby
# Gemfile
gem "fusion-rails", github: "delivery-framework/fusion-rails", branch: "main"
```

```
bin/rails generate fusion_rails:install
bin/rails db:migrate
```

The install overwrites `.claude/skills/` with the gem's copies — the gem is
canonical, because skill improvements are upstreamed into it. Pass
`--no-force-skills` when an app holds local skill edits not yet upstreamed: the
skills installer then refuses on drift and names the files instead of overwriting.

## What's inside

One gem carries the capabilities that used to be eleven:

| Capability | What the app writes |
|---|---|
| [Auto controller](guides/auto-controller.md) | `has_auto_controller scope: -> { … }, permit: [ … ]` |
| [API](guides/api.md) | `has_auto_controller api: :simple` — JSON on the same routes, signed in by a bearer token |
| [Change tracking](guides/change-tracking.md) | `include ChangeTrackable` (installed on ApplicationRecord); encrypted attributes logged as ciphertext |
| [Comments](guides/comments.md) | `include Commentable` |
| [Money](guides/money.md) | `money :price` |
| [UUIDv7 keys](guides/uuid-keys.md) | nothing — every `rails g model` gets uuid primary keys |
| [Users + one-time passcodes](guides/users.md) | installed into the host's own `User` |
| [Email tracking](guides/email-tracking.md) | every outbound email logged as an `OutboundEmail` |
| [Policy](guides/policy.md) | `policy do … end` on every model; field rules reach every auto page, the JSON and the change log; Rails-free core |
| [Mentions](lib/generators/fusion_mention/USAGE) | `Fusion::Mention::Token` — the `@[Type:id label]` grammar agents write, resolved into record chips |
| [Agent layer](fusion-agent/guides/agent.md) | `include Fusion::Agent::Conversational` + `converses_with Agents::SessionAgent` — a second gem in this repo, `gem "fusion-agent"` |

The agent layer is a sibling gemspec in this repository (`fusion-agent/`), the
activestorage move: an opt-in `gem "fusion-agent"` line, resolving from the same
git source at the same revision as fusion-rails — no version matrix, and
`ruby_llm` only lands on apps that chat. Its models never enter the app tree;
see [fusion-agent/README.md](fusion-agent/README.md).

The one deliberately separate repository is multi-tenancy — a real axis of variation
between apps.

Each capability has a full guide under [guides/](guides/README.md) — the call-sites,
the seams an app implements, and the detail the table compresses.

## The Solid layout

Fusion apps run Solid Queue, Cache and Cable in the one database Dokku provides,
with a Postgres schema per connection: `public` for the app, `solid_queue`,
`solid_cache`, `solid_cable` for the stores. Each connection sees only its own
schema, so every schema dump is scoped, `db/schema.rb` stays domain-only, and the
release step is plain `bundle exec rails db:prepare` — no schema-load rake tasks, no
`schema_dump: false`, no environment-check overrides.

The store tables ship as ordinary migrations on their own connections
(`db/queue_migrate`, …), and fusion-rails creates the Postgres schemas ahead of
`db:prepare` / `db:migrate`, so nothing about the layout ever surfaces in the app.
Scaling out later — the queue on its own database — is a `database.yml` edit, not a
redesign.

## Developing the gem

```
bundle exec rake test           # the gem's own suites (Rails-free)
FUSION_RAILS_PATH=$(pwd) exe/fusion new smoke_app   # generate an app against this checkout
```

Module names still reflect the source gems (`FusionMoney`, `FusionUuidKeys`, …);
consolidation moved the files, not the names. History lives in the original repos.
