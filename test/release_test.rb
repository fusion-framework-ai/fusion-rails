require "test_helper"
require_relative "../tasks/release"
require "tmpdir"

# rake release:prepare and rake release:next, on a copy of the files they change.
class ReleaseTest < ActiveSupport::TestCase
  ROOT = File.expand_path("..", __dir__)

  test "both gems are at one version" do
    assert_equal 1, Release.new(ROOT).versions.uniq.size, "fusion-rails and fusion-agent are released together"
  end

  test "prepare sets both gems to the version and dates both changelogs" do
    within_copy do |root|
      Release.new(root).prepare("0.1.0", Date.new(2026, 10, 27))

      assert_equal [ "0.1.0", "0.1.0" ], Release.new(root).versions
      Release::CHANGELOGS.each do |file|
        assert_match(/^## 0\.1\.0 \(2026-10-27\)$/, File.read(File.join(root, file)))
      end
      assert_match(/MINIMUM_RUBY_VERSION = ">= 4\.0"/, File.read(File.join(root, "lib/fusion_rails/version.rb")))
    end
  end

  test "next sets main to the alpha of the version after, with a section for its changes" do
    within_copy do |root|
      release = Release.new(root)
      release.prepare("0.1.0", Date.new(2026, 10, 27))
      release.start("0.2.0")

      assert_equal [ "0.2.0.alpha", "0.2.0.alpha" ], release.versions
      Release::CHANGELOGS.each do |file|
        assert_match(/^## Unreleased\n\n## 0\.1\.0 /, File.read(File.join(root, file)))
      end
    end
  end

  test "neither takes a prerelease" do
    within_copy do |root|
      assert_raises(ArgumentError) { Release.new(root).prepare("0.1.0.alpha") }
      assert_raises(ArgumentError) { Release.new(root).start("0.2.0.alpha") }
    end
  end

  private
    def within_copy
      Dir.mktmpdir do |root|
        (Release::VERSION_FILES + Release::CHANGELOGS).each do |file|
          FileUtils.mkdir_p(File.dirname(File.join(root, file)))
          FileUtils.cp(File.join(ROOT, file), File.join(root, file))
        end
        yield root
      end
    end
end
