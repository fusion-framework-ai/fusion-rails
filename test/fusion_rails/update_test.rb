require "test_helper"
require "fusion_rails/update"
require "tmpdir"

# What bin/rails fusion:update prints, against a throwaway fusion-rails whose
# changelog has two releases.
class UpdateTest < ActiveSupport::TestCase
  setup do
    @tmp = Dir.mktmpdir
    @gem = File.join(@tmp, "fusion-rails")
    @app = File.join(@tmp, "app")
    FileUtils.mkdir_p([ @gem, @app ])
    File.write(File.join(@gem, "CHANGELOG.md"), <<~MARKDOWN)
      # fusion-rails Changelog

      ## 0.2.0 (2026-11-03)

      * Tools live in `app/agents/tools`.

      ### Upgrading

      * Move each tool from `app/models/tools` to `app/agents/tools`.

      ## 0.1.0 (2026-10-27)

      * First public release.
    MARKDOWN
  end

  teardown { FileUtils.rm_rf(@tmp) }

  test "the steps from the version the last install recorded" do
    record_install("0.1.0")

    report = FusionRails::Update.new(@app, specs: installed("0.2.0")).report

    assert_match(/^fusion-rails 0\.1\.0 → 0\.2\.0$/, report)
    assert_match(/^Upgrading to 0\.2\.0:\n\n\* Move each tool/, report)
  end

  test "FROM gives the version when nothing recorded it" do
    report = FusionRails::Update.new(@app, specs: installed("0.2.0")).report
    assert_match(/no record of the version this application was on/, report)

    report = FusionRails::Update.new(@app, from: "0.1.0", specs: installed("0.2.0")).report
    assert_match(/^Upgrading to 0\.2\.0:/, report)
  end

  test "nothing to do between two releases without steps" do
    record_install("0.2.0")

    report = FusionRails::Update.new(@app, specs: installed("0.2.0")).report

    assert_equal "fusion-rails 0.2.0 → 0.2.0: no upgrading steps.\n", report
  end

  private
    def record_install(version)
      FileUtils.mkdir_p(File.join(@app, ".claude"))
      File.write(File.join(@app, FusionSkills::MANIFEST), JSON.generate("sources" => { "fusion-rails" => version }, "files" => {}))
    end

    # Bundler's view of the installed fusion gems: fusion-rails alone, at this version, from the throwaway gem.
    InstalledGem = Data.define(:version, :full_gem_path)
    def installed(version) = { "fusion-rails" => InstalledGem.new(Gem::Version.new(version), @gem) }
end
