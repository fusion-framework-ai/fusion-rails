# frozen_string_literal: true

require "test_helper"
require "fileutils"
require "fusion_rails"

# Email is the one reader that cannot render the logo partial, so it reads a file
# instead — and that file was the gem's mark on a path inside the gem, which an
# application had no way to write to. An application that had rebranded every page
# still signed its email with the fusion mark.
class LogoRasterTest < ActiveSupport::TestCase
  test "falls back to the fusion mark outside an application" do
    assert_nil defined?(Rails.root), "this suite runs Rails-free; the branch under test needs it to stay that way"

    assert_equal "fusion-logo.png", File.basename(FusionRails.logo_raster)
    assert File.exist?(FusionRails.logo_raster), "the fallback has to name a file that is there"
  end

  test "an application's own logo wins" do
    within_app do |root|
      logo = root.join("app/assets/images/logo.png")
      FileUtils.mkdir_p logo.dirname
      File.write logo, "png"

      assert_equal logo.to_s, FusionRails.logo_raster
    end
  end

  test "an application that has not drawn one still gets the mark" do
    within_app do
      assert_equal "fusion-logo.png", File.basename(FusionRails.logo_raster)
    end
  end

  private
    # Railties puts the Rails constant in this suite's way but never gives it a root, so
    # a root is lent for the tests that need one and taken back after — const_set would
    # replace the real constant with a stub and then delete it.
    def within_app
      Dir.mktmpdir do |dir|
        root = Pathname.new(dir)
        Rails.singleton_class.define_method(:root) { root }
        yield root
      ensure
        Rails.singleton_class.remove_method(:root)
      end
    end
end
