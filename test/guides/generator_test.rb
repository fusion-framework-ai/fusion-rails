require_relative "guides_test_helper"

class GuidesGeneratorTest < ActiveSupport::TestCase
  include GuidesTestHelper

  test "the site is an index and a page for each guide" do
    generated do |output|
      assert_equal %w[comments.html index.html money.html], Dir.glob("*.html", base: output).sort

      index = Nokogiri::HTML5(File.read(File.join(output, "index.html")))
      assert_equal "Fusion Rails Guides", index.at_css("title").text
      # The guides are cards, in the catalogue's order, each with its name and its description.
      assert_equal %w[money.html comments.html], index.css(".index .card").map { |a| a["href"] }
      assert_equal %w[Money Comments], index.css(".index .card h2").map { |h| h.text.sub("Work in progress", "").strip }
      # A card carries the summary; the description is the page's own preamble.
      assert_equal "An amount and its currency in one attribute.", index.at_css(".index .card p").text
      assert_equal "How a model takes comments.", index.css(".index .card p").last.text
      assert_includes index.at_css(".version").text, "1.2.3"
    end
  end

  test "a guide's page has its title, its header, its chapters and its body" do
    generated do |output|
      page = Nokogiri::HTML5(File.read(File.join(output, "money.html")))

      assert_equal "Money — Fusion Rails Guides", page.at_css("title").text
      assert_equal "Money", page.at_css(".feature h1").text
      assert_includes page.at_css(".feature").text, "How to declare an amount."
      # The chapters start with the way back to the index.
      assert_equal [ "index.html", "#declaring-an-amount", "#the-column" ], page.css(".chapters a").map { |a| a["href"] }
      assert_equal "comments.html#the-model", page.at_css(".prose p a")["href"]
      assert_nil page.at_css(".feature .work-in-progress")
    end
  end

  test "a guide marked work_in_progress says so" do
    generated do |output|
      page = Nokogiri::HTML5(File.read(File.join(output, "comments.html")))

      assert_equal "Work in progress", page.at_css(".feature .work-in-progress").text
    end
  end

  test "the stylesheet and the script are named by their contents, and the page names them" do
    generated do |output|
      page = Nokogiri::HTML5(File.read(File.join(output, "money.html")))
      stylesheet = page.at_css("link[rel=stylesheet]")["href"]
      script = page.at_css("script[src]")["src"]

      assert_match(%r{\Astylesheets/guides-\h{12}\.css\z}, stylesheet)
      assert_match(%r{\Ajavascripts/guides-\h{12}\.js\z}, script)
      assert File.file?(File.join(output, stylesheet))
      assert File.file?(File.join(output, script))
      assert File.file?(File.join(output, "fonts/instrument-sans.woff2"))
    end
  end

  test "ONLY renders the guides it names" do
    generated(only: "mon") do |output|
      assert_equal %w[index.html money.html], Dir.glob("*.html", base: output).sort
    end
  end

  test "given the site's versions, the header is a menu of them, with this one chosen" do
    versions = [ { label: "Edge", path: "/edge/", current: false }, { label: "0.1.0", path: "/v0.1/", current: true } ]
    generated(versions: versions) do |output|
      menu = Nokogiri::HTML5(File.read(File.join(output, "money.html"))).at_css("select.version")

      assert_equal %w[/edge/ /v0.1/], menu.css("option").map { |option| option["value"] }
      assert_equal "0.1.0", menu.at_css("option[selected]").text
    end
  end

  test "the guides of this repository build with no findings" do
    Dir.mktmpdir do |output|
      assert_empty FusionGuides::Generator.new(output: output, only: nil).generate.map(&:to_s)
    end
  end

  private
    def generated(only: nil, versions: [])
      within_guides do |source|
        Dir.mktmpdir do |output|
          FusionGuides::Generator.new(source: source, output: output, version: "1.2.3", only: only, versions: versions).generate
          yield output
        end
      end
    end
end
