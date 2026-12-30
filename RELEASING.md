# Releasing Fusion

Only a maintainer can release Fusion. The steps need permission to merge into `main` and to push a tag, and RubyGems accepts the gems only from this repository's Release workflow, once the reviewer of its `release` environment approves the run.

fusion-rails, fusion-agent and fusion-mcp are released together, at the version in `FUSION_VERSION`. Before you start, tell the other maintainers, and merge nothing else until the gems are on RubyGems.

On a new branch, set `FUSION_VERSION` to the version being released, such as `0.2.0`. Then prepare the release:

```bash
$ bundle exec rake release:prepare
```

The task sets that version in each gem, builds the gems and commits. In each changelog it gives the `## Unreleased` section the version and the date. A gem with nothing unreleased gets the entry "No changes."

Install the built gems, create an application from them, and run its tests:

```bash
$ bundle exec rake install
$ fusion new tryout
$ cd tryout
$ bin/rails test
```

Open a pull request for the branch and merge it. The merge starts a guides deploy on `main`. Wait for that deploy to finish: one still running when the tag is pushed shows the new version's guides before its gems exist. Then pull `main` and tag the release:

```bash
$ bundle exec rake release:draft
```

The task makes the signed tag `v0.2.0`, pushes it, and drafts a GitHub release from the changelogs' sections. It needs `gh` signed in and a signing key set in git.

Read the draft on GitHub and publish it. Publishing does two things:

* It starts the Release workflow, which waits for the reviewer of the `release` environment. When the reviewer approves the run, it pushes fusion-rails, then fusion-agent and fusion-mcp, to RubyGems.
* It deploys the guides, with the new version as the front page.

To finish, set `FUSION_VERSION` on a new branch to the edge of the next version, such as `0.3.0.alpha`, and run:

```bash
$ bundle exec rake release:next
```

The task sets that version in each gem, opens a new `## Unreleased` section in each changelog and commits. Open a pull request and merge it. Other pull requests can merge again.

## Releasing a Fix

A fix to a released version is made on a stable branch, such as `0-2-stable`. If the branch does not exist, create it from the tag `v0.2.0`. Merge the fix into it, then follow the same steps on that branch, with `FUSION_VERSION` set to `0.2.1`. Leave out `rake release:next`.
