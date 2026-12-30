# fusion-rails

The Fusion platform for Rails, as one gem.

* Website: [fusionrails.org](https://fusionrails.org)
* Guides: [guides.fusionrails.org](https://guides.fusionrails.org)

## Getting started

You need Ruby 4.0 or newer and a running PostgreSQL.

**1. Install the gem:**

```
gem install fusion-rails
```

This also installs Rails, unless Rails 8.1 or newer is already installed.

**2. Create the app:**

```
fusion new myapp
```

The app's Gemfile takes fusion-rails and fusion-agent from RubyGems, at the version you installed. To take both from `main` on GitHub instead, run `fusion new myapp --main`. To add fusion-mcp, which offers the app's models to an MCP client such as Claude, run `fusion new myapp --mcp`.

That produces a complete Rails 8.1+ application: PostgreSQL, Tailwind, authentication,
the Solid trio, and every Fusion capability installed and migrated — plus Fusion's
usage rules for Claude Code, in `.claude/rules/`. No domain models are generated.

An existing app adopts the platform with one line and one generator:

```ruby
# Gemfile
gem "fusion-rails"
```

```
bin/rails generate fusion_rails:install
bin/rails db:migrate
```

The install writes Fusion's usage rules into `.claude/rules/`, over the copies
already there: the gem holds the originals, and improvements are made in it. Pass
`--no-force-skills` when an app has edited them and not yet moved the edit into the
gem: the installer then refuses and names the files instead of overwriting them.

## What's inside

One gem carries the capabilities that used to be eleven:

| Capability | What the app writes |
|---|---|
| [Auto controller](guides/source/auto_controller.md) | `has_auto_controller scope: -> { … }, permit: [ … ]` |
| [Auto API](guides/source/auto_controller.md#auto-api) | `has_auto_controller api: :simple` — JSON on the same routes, signed in by a bearer token |
| [Auto MCP](fusion-mcp/guides/mcp.md) | `has_auto_controller mcp: :read_only` — the model as tools for an MCP client such as Claude, signed in as the user; a third gem in this repo, `gem "fusion-mcp"` |
| [Change tracking](guides/source/active_record_extensions.md) | `include ChangeTrackable` (installed on ApplicationRecord); encrypted attributes logged as ciphertext |
| [Comments](guides/source/active_record_extensions.md) | `include Commentable` |
| [Money](guides/source/active_record_extensions.md) | `money :price` |
| [UUIDv7 keys](guides/source/active_record_extensions.md) | nothing — every `rails g model` gets uuid primary keys |
| [Users + one-time passcodes](guides/source/users_and_access_control.md) | installed into the host's own `User` |
| [Action Mailer extensions](guides/source/action_mailer_extensions.md) | the logo and From address on every email, letter_opener in development, every email sent kept as an `OutboundEmail` |
| [Policy](guides/source/users_and_access_control.md) | `policy do … end` on every model; field rules reach every auto page, the JSON and the change log; Rails-free core |
| [Agent layer](fusion-agent/guides/agent.md) | `include Fusion::Agent::Conversational` + `converses_with AssistantAgent` — a second gem in this repo, `gem "fusion-agent"` |

The agent layer is a sibling gemspec in this repository (`fusion-agent/`), the
activestorage move: an opt-in `gem "fusion-agent"` line, resolving from the same
git source at the same revision as fusion-rails — no version matrix, and
`ruby_llm` only lands on apps that chat. Its models never enter the app tree;
see [fusion-agent/README.md](fusion-agent/README.md).

MCP is a sibling gemspec too (`fusion-mcp/`), so `mcp` and `doorkeeper` only land
on apps that offer their models to an MCP client; see
[fusion-mcp/README.md](fusion-mcp/README.md).

The one deliberately separate repository is multi-tenancy — a real axis of variation
between apps.

Each capability has a full guide under [guides/](guides/README.md) — the call-sites,
the settings and methods an app provides, and the detail the table compresses.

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
bundle exec rake                 # all five suites
bundle exec rake test            # the Rails-free suite
bundle exec rake test:requests   # the request suite, in test/dummy
bundle exec rake test:app        # an application generated from the template, and its tests
bundle exec rake test:agent      # fusion-agent's suite, on its own Gemfile
bundle exec rake test:mcp        # fusion-mcp's suite, on its own Gemfile
bundle exec rake install         # build the gems and install them, with the fusion command
FUSION_RAILS_PATH=$(pwd) exe/fusion new smoke_app   # generate an app against this checkout
```

The request suite runs in its own process because `test/test_helper.rb` defines a plain-Ruby `User`, which the dummy application's `User` would collide with.

Module names still reflect the source gems (`FusionMoney`, `FusionUuidKeys`, …);
consolidation moved the files, not the names. History lives in the original repos.

## Trademarks

The Rails trademarks are the intellectual property of David Heinemeier Hansson, and exclusively licensed to the Rails Foundation. Uses of ‘Rails’ and ‘Ruby on Rails’ in this website are for identification purposes only and do not imply an endorsement by or affiliation with Rails, the trademark owner, or the Rails Foundation.
