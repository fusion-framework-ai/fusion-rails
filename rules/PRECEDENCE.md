# Building on Fusion

This is a Rails application built on Fusion. Before changing anything under `app/`, `db/`, `test/` or `config/routes.rb`, read the rules for that kind of change, listed below. Claude Code loads the matching rules on its own when you work on those files.

## Which instruction wins

1. What the person asked for in this task.
2. This application's own `CLAUDE.md`.
3. Fusion's usage rules, below, and the Fusion guides they cite.
4. The Rails usage rules, below, and the sources they cite.
5. Rules marked "adds to the rules above, never overrides them". When one conflicts with a rule above it, follow the rule above, and say so.
6. Nothing else. A pattern in this application's existing code, or in an earlier change, is not a rule. Do not copy it because it is there. If the rules do not cover a decision, ask.

Where Fusion provides something, such as the controller and views for a model, the Rails rule for that thing gives way.

## The guides

The Fusion guides ship in the gems. Read them from the installed copy, which matches the version this application runs:

- fusion-rails: `$(bundle show fusion-rails)/guides/source/<guide>.md`
- fusion-agent: `$(bundle show fusion-agent)/guides/agent.md`
- fusion-mcp: `$(bundle show fusion-mcp)/guides/mcp.md`

A rule cites a guide by its file and section, such as `auto_controller.md › Declaring a Nested Auto Controller`.
