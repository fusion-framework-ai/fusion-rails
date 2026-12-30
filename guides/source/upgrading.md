# Upgrading Fusion

fusion-rails, fusion-agent and fusion-mcp are released together, at one version, and each release lists the steps an application takes to move to it.

--------------------------------------------------------------------------------

## Upgrading an Application

Update the Fusion gems together, because fusion-agent and fusion-mcp each require fusion-rails at their own version. Then run `fusion:update`:

```bash
$ bundle update fusion-rails fusion-agent
$ bin/rails fusion:update
```

If the application bundles fusion-mcp, name it in `bundle update` too.

`fusion:update` prints the upgrading steps of every release since the application last ran it, then installs the new version's usage rules for Claude Code into `.claude/rules/`. Apply each step it prints. Then migrate the database and run the tests:

```bash
$ bin/rails db:migrate
$ bin/rails test
```

Fusion adds one test to the application's suite. It fails while the usage rules in `.claude/rules/` are older than the gems, so a coding agent never works from the rules of a version the application has left.

`fusion:update` reads the version the application was on from the record it keeps beside the usage rules. An application made with `--skip-claude-rules` has no such record, so give the version it was on:

```bash
$ bin/rails fusion:update FROM=0.1.0
```

## Version Numbers

Until 1.0, a version is `0.MINOR.PATCH`:

* A patch release, such as 0.4.2, fixes bugs. It changes no behavior, and an application moves to it with no steps.
* A minor release, such as 0.5.0, adds features and can change behavior. Its upgrading steps say what an application changes.

Only the latest release receives fixes. From 1.0, a change that an application must act on waits for a major release.

## Deprecations

Before a release removes or renames anything, the release before it deprecates it. The old way still works, and each use prints a deprecation warning that names the new way. Change the code to the new way while the warning shows, because the next minor release removes the old way.

The warnings follow the application's deprecation settings, under the names `:fusion_rails` and `:fusion_agent`. To make them fail the tests:

```ruby
# config/environments/test.rb
config.active_support.deprecation = :raise
```

## Following Edge

`main` in the fusion-rails repository holds the next release, with a version such as `0.5.0.alpha`. To build against it, take the gems from GitHub:

```ruby
# Gemfile
git "https://github.com/fusion-framework-ai/fusion-rails.git", branch: "main" do
  gem "fusion-rails"
  gem "fusion-agent"
end
```

If the application bundles fusion-mcp, add `gem "fusion-mcp"` to the block.

To create a new application on edge, run `fusion new my_app --main`.

Every commit on `main` has the same version, so on edge `fusion:update` prints every upgrading step not yet released, including any the application has applied already.
