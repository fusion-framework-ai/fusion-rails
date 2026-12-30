# fusion-mcp

Offers a Fusion application's models to an MCP client, such as Claude, as an opt-in sibling of fusion-rails, from the same repository at the same version.

A model says what it offers on its auto controller:

```ruby
class Invoice < ApplicationRecord
  has_auto_controller mcp: :read_only
end
```

The application then serves `find_invoices` and `show_invoice` at `/mcp`. A user signs a client in with OAuth, or sends an access token, and each tool runs the model's own auto controller action as that user. The scope, the policy and the JSON are those of the application's pages and API.

## Install

fusion-mcp requires fusion-rails at its own version, so add both:

```ruby
# Gemfile
gem "fusion-rails"
gem "fusion-mcp"
```

```
bin/rails fusion_mcp:install       # the sign-in's migration, the routes, the safelist, the usage rules
bin/rails db:migrate
```

## The shape

| You declare | A client is offered |
|---|---|
| `mcp: :read_only` | `find_invoices`, `show_invoice` |
| `mcp: :read_write` | the above, plus `create_invoice` and `update_invoice` |
| `mcp: :write_only` | `create_invoice`, `update_invoice` |
| `mcp: { only: %i[ show destroy ] }` | `show_invoice`, `destroy_invoice` |

The full guide: [guides/mcp.md](guides/mcp.md).

## Developing

```
cd fusion-mcp
bundle install
bundle exec rake test    # runs in fusion-rails' test application, ../test/dummy
```
