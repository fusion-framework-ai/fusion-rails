# MCP

fusion-mcp lets a user connect an assistant of their own, such as Claude, to the application's records over the [Model Context Protocol](https://modelcontextprotocol.io) (MCP). You choose the models and the actions with one option of [`has_auto_controller`](../../guides/source/auto_controller.md), and each tool runs the model's own controller action as that user.

--------------------------------------------------------------------------------

## Installing fusion-mcp

fusion-mcp is a gem of its own, released with fusion-rails at the same version. To create an application with it installed, run `fusion new my_app --mcp`. To add it to an application you already have, run:

```bash
$ bundle add fusion-mcp
$ bin/rails fusion_mcp:install
$ bin/rails db:migrate
```

The installer adds the migration for the tables that a client's sign-in is kept in, and draws the routes in `config/routes.rb`:

```ruby
# config/routes.rb
Rails.application.routes.draw do
  Fusion::Mcp.draw_routes(self)
end
```

The application also needs [access tokens](../../guides/source/auto_controller.md#signing-in-with-an-access-token), which `fusion new` installs. If the application has none, run `bin/rails generate fusion_user_access_token`.

Then link to the Connected apps page from the menu under the user's picture. The page tells a user how to connect a client, and lets them disconnect one:

```erb
<%# app/views/layouts/navbar/_user.html.erb %>
<li><%= link_to "Connected apps", oauth_authorized_applications_path %></li>
```

## Offering a Model over MCP

To offer a model to an MCP client, add `mcp:` to its auto controller:

```ruby
# app/models/invoice.rb
class Invoice < ApplicationRecord
  has_auto_controller key_attributes: [ :number, :client_id, :status, :price_after_tax ],
    mcp: :read_only
end
```

A client can now find and show the invoices that its user can see. `mcp:` takes one of four values:

* `:read_only` offers `index` and `show`.
* `:read_write` offers `index`, `show`, `create` and `update`.
* `:write_only` offers `create` and `update`.
* `{ only: %i[ index show destroy ] }` offers the actions it names. It takes `index`, `show`, `create`, `update` and `destroy`.

We recommend `:read_only`. A tool that writes saves the record at once, as the user, with no form for the user to check first. Offer `create` and `update` only for a model where that is acceptable. A client can delete a record only when `only:` names `destroy`.

WARNING: `mcp:` offers an action only when the controller has it. With `has_auto_controller only: %i[ index show ], mcp: :read_write`, a client is offered `index` and `show`. An action that `mcp: { only: }` names and the controller does not have stops the application from starting.

`mcp:` and [`api:`](../../guides/source/auto_controller.md#auto-api) are separate. A model can declare either, both or neither.

### Offering a Nested Auto Controller

A [nested auto controller](../../guides/source/auto_controller.md#declaring-a-nested-auto-controller) offers its actions only when its own declaration has `mcp:`:

```ruby
# app/models/invoice/line_item.rb
class Invoice::LineItem < ApplicationRecord
  has_nested_auto_controller Invoice, mcp: :read_only
end
```

Each of its tools takes the parent's id, here `invoice_id`, and reaches only that invoice's line items. `parent_scope:` and `authorized_by_parent:` apply to a tool as they apply to the pages.

## The Tools a Client Is Offered

The application has one MCP server, at `/mcp`, named for the application. It offers one tool for each action that a model's `mcp:` names:

| Action | Tool | Arguments |
|---|---|---|
| `index` | `find_invoices` | `query`, `page`, and one for each enum of the model, such as `status` |
| `show` | `show_invoice` | `id` |
| `create` | `create_invoice` | the attributes that `permit:` names |
| `update` | `update_invoice` | `id`, and the attributes to change |
| `destroy` | `destroy_invoice` | `id` |

The tools of a nested auto controller carry the parent's name: `find_invoice_line_items` and `show_invoice_line_item`. A second auto controller of the same model, declared with `controller_name:`, has tools named for that controller.

A tool runs the controller's action, so a tool and the model's pages follow the same rules:

* The [scope](../../guides/source/auto_controller.md#scoping-the-records-to-a-user-or-an-account) limits the records.
* The model's [policy](../../guides/source/users_and_access_control.md) decides what the user may see, create, edit and destroy.
* A [field level policy check](../../guides/source/users_and_access_control.md#field-level-policy-checks) withholds an attribute from a user who may not read it.
* `create_invoice` and `update_invoice` write only the attributes that `permit:` names. They do not take the nested attributes of a child record.

### What a Tool Returns

A tool returns the JSON that [`api: :simple`](../../guides/source/auto_controller.md#the-default-response-for-a-record) returns for the same record, whether or not the model declares `api:`. To change it, [replace the JSON template](../../guides/source/auto_controller.md#replacing-the-json-templates).

`find_invoices` returns one page of records, with the number of the next page when there is one:

```json
{
  "records": [
    {
      "id": "01a10cc6-550d-7beb-b6e0-7c0d6a8d6f05",
      "type": "Invoice",
      "number": "INV-1041",
      "status": "issued",
      "url": "https://app.example.com/invoices/01a10cc6-550d-7beb-b6e0-7c0d6a8d6f05"
    }
  ],
  "next_page": 2
}
```

`destroy_invoice` returns `{ "destroyed": true }`.

### What a Tool Returns When It Fails

A tool that fails returns an error that the client can read, and changes nothing:

* When the policy refuses the user, the error is `{ "error": "You don't have permission to do that." }`.
* When there is no record with that `id` in the controller's scope, the error is `{ "error": "There is no such invoice, or you may not see it." }`.
* When the record does not save, the error holds each attribute's errors, as in `{ "errors": { "number": [ "can't be blank" ] } }`.

## Signing a Client In

Every signed-in user can connect a client. The client acts as that user, so it reaches what the user's role and the models' policies allow.

The user gives the client the application's address, such as `https://app.example.com/mcp`. In Claude Code:

```bash
$ claude mcp add --transport http invoicing https://app.example.com/mcp
```

The Connected apps page shows the user the address and the commands, with the steps for Claude, Claude Code, ChatGPT and Codex. It lists only clients that sign in by a client ID metadata document, because the application accepts no other way.

The client opens the application in the user's browser. The user signs in if they are not signed in, and the application asks whether to connect the client. The page names the client, says what the client can do, and shows the address the browser returns to. When the user clicks **Connect**, the client receives a token and can use the tools as that user.

When a model offers a tool that writes, a client asks to read and write, and the page says that the client can create and change records. If no model offers such a tool, a client asks only to read. To give a client less than the application offers, [sign it in with a Read access token](#signing-in-with-an-access-token).

The sign-in is [Doorkeeper](https://github.com/doorkeeper-gem/doorkeeper)'s, and fusion-mcp configures it, so the application has no Doorkeeper initializer of its own. The configuration follows the [MCP authorization specification](https://modelcontextprotocol.io/specification/2025-11-25/basic/authorization):

* A client names itself by the URL of its client ID metadata document. Nobody registers a client, and the application has no page that lists them all.
* A client proves each sign-in with PKCE.
* A token lasts one hour, and the client renews it without the user.
* A token is issued for the application's own address, and the endpoint accepts no token issued for another.
* The application must be served over HTTPS. A client on the user's own machine, such as Claude Code, receives its sign-in at `localhost`.

### Signing In with an Access Token

A client that cannot sign in with OAuth, such as a script, sends one of the user's [access tokens](../../guides/source/auto_controller.md#signing-in-with-an-access-token) in every request as `Authorization: Bearer <token>`. In Claude Code:

```bash
$ claude mcp add --transport http invoicing https://app.example.com/mcp \
    --header "Authorization: Bearer <token>"
```

A Read token is offered the tools that read. A Read and write token is also offered the tools that create, update and destroy.

### Disconnecting a Client

To stop a client they signed in, the user opens the Connected apps page and clicks **Disconnect** beside it. Its tokens stop working at once. To stop a client that has an access token, the user revokes the token. A deactivated user's clients are refused.

### Status Codes

A request to `/mcp` gets one of these responses before any tool runs:

* `401`: for no token, an unknown or revoked token, an expired token, or a token issued for another address. The response tells the client where to sign in.
* `404`: when no model declares `mcp:`.
