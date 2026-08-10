# frozen_string_literal: true

require "test_helper"

# The mark drifted into three copies once before — an inline partial here, a logo.svg and
# a logo.png shipped by another generator, both the same two squares with the colours
# written in rather than inherited. Nothing noticed, because nothing was looking.
class LogoTemplatesTest < ActiveSupport::TestCase
  GENERATORS = File.expand_path("../../lib/generators", __dir__)

  test "the mark is drawn in one place" do
    artwork = Dir[File.join(GENERATORS, "**/templates/**/logo.{svg,png}")]

    assert_empty relative(artwork),
      "the mark lives in app/views/fusion/_logo.html.erb, drawn in currentColor so it " \
      "follows the theme. A copy shipped into an application cannot."
  end

  test "no shipped view reaches for a logo an application would have to own" do
    reaching = Dir[File.join(GENERATORS, "**/templates/**/*.erb")].select do |view|
      File.read(view).match?(/image_tag ["']logo\./)
    end

    assert_empty relative(reaching),
      'render "shared/logo" instead — it is the one file an application changes to ' \
      "become its own brand."
  end

  private
    def relative(paths) = paths.map { |path| path.delete_prefix("#{GENERATORS}/") }
end
