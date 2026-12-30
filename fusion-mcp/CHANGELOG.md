# fusion-mcp Changelog

## Unreleased

* First release. fusion-mcp offers an application's models to an MCP client, such as Claude. A model that declares `has_auto_controller mcp:` is served at one endpoint, `/mcp`, with a tool for each action it offers: `find_invoices`, `show_invoice`, `create_invoice`, `update_invoice` and `destroy_invoice`. A nested auto controller's tools take the parent's id, as in `find_invoice_line_items`. Each tool runs the model's own auto controller action as the user who signed the client in, so the scope, the policy, the field level policy checks and the permitted attributes are those of the pages, and the result is the JSON of `api: :simple`. Every signed-in user may connect a client.
* A user signs a client in with OAuth, which is Doorkeeper's, configured by fusion-mcp to the MCP authorization specification. A client asks to read, and to write when a model offers a tool that writes, and the Connect page says which. A client can also send one of the user's access tokens as `Authorization: Bearer <token>`. A Read token, or a client signed in to read, is offered no tool that writes. The Connected apps page, at `/oauth/authorized_applications`, lists each client with what it may do, gives the address and the steps to connect Claude, Claude Code, ChatGPT and Codex, and disconnects a client.
* `bin/rails fusion_mcp:install` adds the migration for the sign-in's tables and draws the routes. `fusion new` installs fusion-mcp in a new application, and `fusion new my_app --skip-mcp` leaves it out.

### Upgrading

* An application that offered an agent's record tools over MCP with fusion-agent 0.1.0 moves to fusion-mcp. Add `gem "fusion-mcp"` to the Gemfile and run `bin/rails fusion_mcp:install`. The installer leaves the `create_oauth_tables` migration the application already has, and its tables do not change. Declare `mcp:` on each model to offer, such as `has_auto_controller mcp: :read_only`. Then tell each user to add the new address, `/mcp`, to their client and to connect it again, from the Connected apps page: a token issued for an agent's address is refused.
