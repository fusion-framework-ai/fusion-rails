require "test_helper"
require "fusion_rails/changelog"
require "tmpdir"

class ChangelogTest < ActiveSupport::TestCase
  CHANGELOG = <<~MARKDOWN
    # fusion-rails Changelog

    ## Unreleased

    * `has_auto_controller` takes `menu_label:`.

    ### Upgrading

    * Run `bin/rails generate fusion_change` for the new column.

    ## 0.3.0 (2026-12-01)

    * `stub_agent_reply` is removed.

    ### Upgrading

    * Wrap the test in `script_agent_responses(agent_reply(...))`.

    ## 0.2.1 (2026-11-10)

    * A search for a quoted phrase no longer fails.

    ## 0.2.0 (2026-11-03)

    * Tools live in `app/agents/tools`.

    ### Upgrading

    * Move each tool from `app/models/tools` to `app/agents/tools`.

    ## 0.1.0 (2026-10-27)

    * First public release.
  MARKDOWN

  test "the upgrading steps between two releases, oldest first" do
    with_changelog do |changelog|
      assert_equal [ "0.2.0", "0.3.0" ], changelog.upgrading(from: "0.1.0", to: "0.3.0").map(&:first)
      assert_equal "* Move each tool from `app/models/tools` to `app/agents/tools`.",
        changelog.upgrading(from: "0.1.0", to: "0.3.0").first.last
      assert_empty changelog.upgrading(from: "0.2.0", to: "0.2.1")
    end
  end

  test "an application on edge also gets the unreleased steps" do
    with_changelog do |changelog|
      assert_equal [ "0.3.0", "Unreleased" ], changelog.upgrading(from: "0.2.1", to: "0.4.0.alpha").map(&:first)
    end
  end

  test "a release names the unreleased section, and the next opens a new one" do
    with_changelog do |changelog|
      changelog.release("0.4.0", Date.new(2026, 12, 15))
      assert_match(/^## 0\.4\.0 \(2026-12-15\)$/, File.read(changelog.path))
      assert_no_match(/^## Unreleased$/, File.read(changelog.path))

      changelog.open_unreleased
      assert_match(/^## Unreleased\n\n## 0\.4\.0 /, File.read(changelog.path))
    end
  end

  test "a release refuses a changelog with nothing unreleased" do
    with_changelog do |changelog|
      changelog.release("0.4.0", Date.new(2026, 12, 15))
      assert_raises(ArgumentError) { changelog.release("0.5.0", Date.new(2026, 12, 20)) }
    end
  end

  test "a release with nothing unreleased says so" do
    with_changelog(CHANGELOG.sub(/(?<=^## Unreleased\n).*?(?=^## 0\.3\.0)/m, "\n")) do |changelog|
      changelog.release("0.4.0", Date.new(2026, 12, 15))

      assert_match(/^## 0\.4\.0 \(2026-12-15\)\n\n\* No changes\.\n\n## 0\.3\.0 /, File.read(changelog.path))
      assert_equal "* No changes.", changelog.notes("0.4.0")
    end
  end

  test "the notes of a release are its section, without the heading" do
    with_changelog do |changelog|
      assert_equal "* A search for a quoted phrase no longer fails.", changelog.notes("0.2.1")
      assert_raises(ArgumentError) { changelog.notes("0.9.0") }
    end
  end

  private
    def with_changelog(text = CHANGELOG)
      Dir.mktmpdir do |dir|
        path = File.join(dir, "CHANGELOG.md")
        File.write(path, text)
        yield FusionRails::Changelog.new(path)
      end
    end
end
