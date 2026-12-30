---
paths: Gemfile, Gemfile.lock
---

# Upgrading: Fusion rules

## Update the Fusion gems together, then run fusion:update

Update fusion-rails, fusion-agent and, if the application bundles it, fusion-mcp in one `bundle update`, never one alone: each requires fusion-rails at its own version. Then run `bin/rails fusion:update` and apply every upgrading step it prints. Migrate the database and run the tests last. (`upgrading.md › Upgrading an Application`)

```bash
bundle update fusion-rails fusion-agent
bin/rails fusion:update
```

## Clear a deprecation warning when it appears

A deprecation warning from fusion-rails or fusion-agent names the new way. Change the code to it at once, because the next minor release removes the old way. (`upgrading.md › Deprecations`)
