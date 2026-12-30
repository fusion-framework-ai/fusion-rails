# Contributing to Fusion Rails

Fusion Rails is open source. Anyone who uses it can report a bug, fix one, or make a guide clearer.

--------------------------------------------------------------------------------

## Reporting a Bug

Report a bug as an [issue on GitHub](https://github.com/fusion-framework-ai/fusion-rails/issues). Search the open issues first, because someone may have reported it already.

A bug that a maintainer can reproduce is fixed soonest. Put these in the issue:

* The versions of fusion-rails, Rails and Ruby.
* The steps that reproduce the bug. Steps that start from `fusion new` are the easiest to follow.
* What you expected, and what happened instead, with the full error and its backtrace.

Run these in the application to find the versions:

```bash
$ bundle info fusion-rails
$ bin/rails -v
$ ruby -v
```

## Reporting a Security Problem

Never report a security problem in a public issue: everyone can read it before there is a fix. Report it privately, as the [security policy](https://github.com/fusion-framework-ai/fusion-rails/security/policy) describes. On the repository's **Security** tab, choose **Report a vulnerability**. Only the maintainers can read the report.

## Running the Test Suites

You need Ruby 4 and a running PostgreSQL. Clone the repository and install its gems:

```bash
$ git clone https://github.com/fusion-framework-ai/fusion-rails.git
$ cd fusion-rails
$ bundle install
```

Run every suite before you open a pull request:

```bash
$ bundle exec rake
```

While you work, run the suite your change touches:

* `bundle exec rake test` runs the suite that needs no Rails application, such as the policies, money, the generators and the guides.
* `bundle exec rake test:requests` runs the request tests against the small Rails application in `test/dummy`.
* `bundle exec rake test:app` generates an application from Fusion's template into `tmp/fusion_app` and runs that application's tests. It uses SQLite; to use PostgreSQL, set `DB=postgresql`.
* `bundle exec rake test:agent` runs fusion-agent's suite, in `fusion-agent/` on its own Gemfile. It needs PostgreSQL and ffmpeg.
* `bundle exec rake test:mcp` runs fusion-mcp's suite, in `fusion-mcp/` on its own Gemfile, against the application in `test/dummy`.

To run one file of the first suite, name it in `TEST`:

```bash
$ bundle exec rake test TEST=test/fusion_money/money_test.rb
```

To try a change by hand, generate an application that takes Fusion from your checkout:

```bash
$ FUSION_RAILS_PATH=$(pwd) exe/fusion new smoke_app
```

CI runs every suite on each pull request, and runs `test:app` on both SQLite and PostgreSQL.

## Changing the Guides

The guides are markdown files in `guides/source/`, the agent guide is in `fusion-agent/guides/`, and the MCP guide is in `fusion-mcp/guides/`. Each guide has an entry in `guides/source/documents.yaml`, with its name, URL, summary and description. Write them in US English. Everyone in an example or a picture has a generic name, such as Jane Doe at jane.doe@example.com.

Build the site, then open `guides/output/index.html` in a browser:

```bash
$ bundle exec rake guides:generate
```

To build only the guides you are changing, name them in `ONLY`, as in `ONLY=testing,upgrading`. The links of every guide are still checked.

Before you open a pull request, run the linter, which CI also runs:

```bash
$ bundle exec rake guides:lint
```

It fails on any of these:

* A link to a page, an anchor or a file that does not exist.
* A guide that `documents.yaml` does not list.
* A guide with no title, or no line of dashes under its preamble.
* A code fence with no language.
* A paragraph broken across lines. One paragraph is one line.

## Opening a Pull Request

Branch from `main`, and open the pull request against `main`. Keep one change in one pull request.

If the pull request changes what an application gets, add an entry to `CHANGELOG.md` under `## Unreleased`. A change to fusion-agent goes in `fusion-agent/CHANGELOG.md`, and a change to fusion-mcp in `fusion-mcp/CHANGELOG.md`. The entry says what an application now does, as its developer sees it, not how the code changed:

```markdown
* The invitations list shows the date each invitation was sent, and no longer shows an expired invitation as pending.
```

If an application must change to take the fix, add the step under `### Upgrading`. `bin/rails fusion:update` prints these steps when an application moves to the release. See [Upgrading Fusion](upgrading.md).

CI fails a pull request that changes `app/`, `config/`, `exe/`, `lib/` or `rules/` without a changelog entry. If no application would notice the change, as with a test, a comment or a guide, it needs the **no changelog** label instead. Only a maintainer can add a label, so ask for it in the pull request's description.
