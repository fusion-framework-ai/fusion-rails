---
paths: app/models/**, app/controllers/**, config/routes.rb
---

# MCP: Fusion rules

## An MCP client gets a model's tools from the model's declaration

To let a user connect Claude, or another MCP client, to a model, declare `mcp:` on its `has_auto_controller`. The application serves every such model at one endpoint, `/mcp`, and each tool runs the model's own auto controller action as the user who signed the client in. Do not write an MCP server, a tool endpoint or a Doorkeeper initializer of your own, and do not offer a model through an agent. (`mcp.md › Offering a Model over MCP`)

```ruby
# Good: app/models/invoice.rb
class Invoice < ApplicationRecord
  has_auto_controller mcp: :read_only
end

# BAD, DO NOT DO THIS
post "/mcp", to: "tools#call"
```

## Offer `:read_only` unless the person asks for a client that writes

A tool that writes saves the record at once, with no form for the user to check. Declare `mcp: :read_write`, `mcp: :write_only` or `destroy` in `mcp: { only: }` only when the person asks for it for that model. (`mcp.md › Offering a Model over MCP`)

## What a client may reach is the model's policy and scope

A tool reaches what the signed-in user's policy and the controller's `scope:` allow. To limit what a client sees or changes, change the policy or the scope, which limit the pages and the API too. Do not add a check for MCP alone. (`mcp.md › The Tools a Client Is Offered`)
