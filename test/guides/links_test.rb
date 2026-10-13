require_relative "guides_test_helper"

class GuidesLinksTest < ActiveSupport::TestCase
  include GuidesTestHelper

  test "a link to a guide becomes a link to its page, anchor kept" do
    within_links do |links|
      assert_equal "comments.html#the-model", links.rewrite("comments.md#the-model")
      assert_equal "comments.html", links.rewrite("./comments.md")
      assert_empty links.broken
    end
  end

  test "a link to another file of the repository becomes its address on GitHub" do
    within_links do |links, root|
      File.write(File.join(root, "README.md"), "# Readme")
      FileUtils.mkdir_p(File.join(root, "lib"))

      assert_equal "https://example.test/repo/blob/main/README.md#install", links.rewrite("../../README.md#install")
      assert_equal "https://example.test/repo/tree/main/lib", links.rewrite("../../lib")
    end
  end

  test "an image under guides/assets keeps its place beside the page" do
    within_links do |links, root|
      FileUtils.mkdir_p(File.join(root, "guides/assets/images"))
      File.write(File.join(root, "guides/assets/images/tab.png"), "png")

      assert_equal "images/tab.png", links.rewrite("../assets/images/tab.png")
      assert_empty links.broken
    end
  end

  test "an anchor, an address and a mail link pass unchanged" do
    within_links do |links|
      %w[#the-column https://rubyonrails.org mailto:someone@example.test].each do |href|
        assert_equal href, links.rewrite(href)
      end
    end
  end

  test "a link to a file that does not exist is recorded" do
    within_links do |links|
      links.rewrite("monie.md")

      assert_equal [ "monie.md" ], links.broken
    end
  end

  private
    def within_links
      within_guides do |source, root|
        root = File.realpath(root)
        source = File.join(root, "guides/source")
        catalogue = FusionGuides::Catalogue.new(source)
        yield FusionGuides::Links.new(catalogue: catalogue, source: File.join(source, "money.md"), root: root,
                                      assets: File.join(root, "guides/assets"), repository_url: "https://example.test/repo"), root
      end
    end
end
