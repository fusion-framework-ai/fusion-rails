require_relative "guides_test_helper"

class GuidesCatalogueTest < ActiveSupport::TestCase
  include GuidesTestHelper

  test "the sections hold their guides in order, each with its file" do
    within_guides do |source|
      catalogue = FusionGuides::Catalogue.new(source)

      assert_equal [ "Models" ], catalogue.sections.map(&:name)
      assert_equal %w[money.html comments.html], catalogue.entries.map(&:url)
      assert_equal File.join(source, "money.md"), catalogue.entries.first.source
      assert catalogue.entries.last.work_in_progress?
      assert_not catalogue.entries.first.work_in_progress?
    end
  end

  test "a guide can be written outside the source directory" do
    within_guides("comments.md" => nil) do |source, root|
      File.write(File.join(root, "elsewhere.md"), COMMENTS)
      File.write(File.join(source, "documents.yaml"), manifest.sub("url: comments.html", "url: comments.html\n      source: ../../elsewhere.md"))

      entry = FusionGuides::Catalogue.new(source).entries.last

      assert_equal File.realpath(File.join(root, "elsewhere.md")), File.realpath(entry.source)
    end
  end

  test "a guide listed twice is refused" do
    twice = manifest("    - name: Money Again\n      url: money.html\n      description: The same page.")

    within_guides("documents.yaml" => twice) do |source|
      error = assert_raises(FusionGuides::Catalogue::Invalid) { FusionGuides::Catalogue.new(source) }
      assert_match(/money.html more than once/, error.message)
    end
  end

  test "a listed guide with no file is refused" do
    within_guides("comments.md" => nil) do |source|
      error = assert_raises(FusionGuides::Catalogue::Invalid) { FusionGuides::Catalogue.new(source) }
      assert_match(/comments.md/, error.message)
    end
  end

  test "a file the manifest does not list is reported" do
    within_guides("stray.md" => "# Stray") do |source|
      assert_equal [ File.join(source, "stray.md") ], FusionGuides::Catalogue.new(source).unlisted
    end
  end
end
