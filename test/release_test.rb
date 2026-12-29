require "test_helper"
require_relative "../tasks/release"
require "tmpdir"

# rake release:prepare and rake release:next, on a copy of the files they change.
class ReleaseTest < ActiveSupport::TestCase
  ROOT = File.expand_path("..", __dir__)

  test "FUSION_VERSION and both gems are at one version" do
    release = Release.new(ROOT)

    assert_equal [ release.version.to_s ], release.versions.uniq, "fusion-rails and fusion-agent are released together, at the version FUSION_VERSION holds"
  end

  test "both gemspecs take their version from FUSION_VERSION" do
    release = Release.new(ROOT)

    Release::GEMS.each do |name, directory|
      spec = Gem::Specification.load(File.join(ROOT, directory, "#{name}.gemspec"))
      assert_equal release.version, spec.version, name
    end
  end

  test "prepare sets both gems to the version in FUSION_VERSION and dates both changelogs" do
    within_copy("0.1.0") do |root|
      Release.new(root).prepare(Date.new(2026, 10, 27))

      assert_equal [ "0.1.0", "0.1.0" ], Release.new(root).versions
      Release::CHANGELOGS.each_value do |file|
        assert_match(/^## 0\.1\.0 \(2026-10-27\)$/, File.read(File.join(root, file)))
      end
      assert_match(/MINIMUM_RUBY_VERSION = ">= 4\.0"/, File.read(File.join(root, "lib/fusion_rails/version.rb")))
    end
  end

  test "next sets both gems to the alpha in FUSION_VERSION, with a section for its changes" do
    within_copy("0.1.0") do |root|
      release = Release.new(root)
      release.prepare(Date.new(2026, 10, 27))
      File.write(File.join(root, Release::VERSION_FILE), "0.2.0.alpha\n")
      release.start

      assert_equal [ "0.2.0.alpha", "0.2.0.alpha" ], release.versions
      Release::CHANGELOGS.each_value do |file|
        assert_match(/^## Unreleased\n\n## 0\.1\.0 /, File.read(File.join(root, file)))
      end
    end
  end

  test "prepare refuses a prerelease, and next refuses a release" do
    within_copy("0.1.0.alpha") { |root| assert_raises(ArgumentError) { Release.new(root).prepare } }
    within_copy("0.2.0") { |root| assert_raises(ArgumentError) { Release.new(root).start } }
  end

  test "the notes of a release are each gem's changes in it" do
    within_copy("0.1.0") do |root|
      File.write(File.join(root, "CHANGELOG.md"), "# fusion-rails Changelog\n\n## Unreleased\n\n* Search finds a quoted phrase.\n")
      File.write(File.join(root, "fusion-agent/CHANGELOG.md"), "# fusion-agent Changelog\n\n## Unreleased\n")
      release = Release.new(root)
      release.prepare(Date.new(2026, 10, 27))

      assert_equal "## fusion-rails\n\n* Search finds a quoted phrase.\n\n## fusion-agent\n\n* No changes.\n", release.notes
    end
  end

  private
    def within_copy(version)
      Dir.mktmpdir do |root|
        Release::VERSION_FILES.each do |file|
          FileUtils.mkdir_p(File.dirname(File.join(root, file)))
          FileUtils.cp(File.join(ROOT, file), File.join(root, file))
        end
        # Its own changelogs: on the commit of a release, the repository's have no
        # unreleased section to name.
        Release::CHANGELOGS.each do |name, file|
          File.write(File.join(root, file), "# #{name} Changelog\n\n## Unreleased\n\n* Search finds a quoted phrase.\n")
        end
        File.write(File.join(root, Release::VERSION_FILE), "#{version}\n")
        yield root
      end
    end
end
