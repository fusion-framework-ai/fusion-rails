require_relative "guides_test_helper"

class GuidesMarkdownTest < ActiveSupport::TestCase
  include GuidesTestHelper

  test "headings are numbered, anchored and listed as chapters" do
    within_guides do |source|
      page = render(source, "money.md")
      body = Nokogiri::HTML5.fragment(page.body)

      assert_equal "declaring-an-amount", body.at_css("h2")["id"]
      assert_equal "1 Declaring an Amount", body.at_css("h2").text
      assert_equal "1.1 The Column", body.at_css("h3").text
      assert_equal "#the-column", body.at_css("h3 a.anchor")["href"]
      assert_equal [ "1" ], page.chapters.map { |chapter| chapter.number.to_s }
      assert_equal [ "1.1" ], page.chapters.first.sections.map(&:number)
      assert_equal %w[declaring-an-amount the-column], page.ids
    end
  end

  test "a heading that repeats takes the suffix GitHub gives it" do
    within_guides("comments.md" => "# Comments\n\n## Usage\n\n## Usage\n\n## Usage\n") do |source|
      assert_equal %w[usage usage-1 usage-2], render(source, "comments.md").ids
    end
  end

  test "an anchor follows GitHub's rule" do
    assert_equal "whats-new-in-81", FusionGuides::Markdown.slug("What's New in 8.1?")
    assert_equal "the-money-macro", FusionGuides::Markdown.slug("The `money` Macro".delete("`"))
    assert_equal "users--sign-in", FusionGuides::Markdown.slug("Users & Sign-In")
  end

  test "a link to another site opens in a new window, and a link to a guide does not" do
    source = "# Comments\n\n## Usage\n\nSee [Rails](https://guides.rubyonrails.org/security.html) and [Usage](#usage).\n"

    within_guides("comments.md" => source) do |guides|
      links = Nokogiri::HTML5.fragment(render(guides, "comments.md").body).css("p a")

      assert_equal [ "_blank", nil ], links.map { |a| a["target"] }
      assert_equal [ "noopener", nil ], links.map { |a| a["rel"] }
    end
  end

  test "the header renders apart from the body" do
    within_guides do |source|
      page = render(source, "money.md")

      assert_includes page.header, "After reading this guide, you will know:"
      assert_not_includes page.body, "After reading this guide"
    end
  end

  test "a paragraph that opens NOTE, TIP or WARNING is a callout" do
    within_guides do |source|
      callout = Nokogiri::HTML5.fragment(render(source, "money.md").body).at_css(".callout.note")

      assert_equal "Note The column holds cents.", callout.text.strip
    end
  end

  test "code is highlighted and carries what the button copies" do
    within_guides do |source|
      body = Nokogiri::HTML5.fragment(render(source, "money.md").body)

      assert_equal "ruby", body.at_css("pre.highlight")["data-language"]
      assert body.at_css("pre.highlight span"), "expected Rouge's spans"
      assert_equal "money :price", body.at_css("button.copy")["data-copy"]
    end
  end

  test "a console block copies its commands, without prompts or output" do
    text = "# Comments\n\n```bash\n$ bin/rails db:migrate\n== migrated\n$ bin/rails test\n```\n"

    within_guides("comments.md" => text) do |source|
      button = Nokogiri::HTML5.fragment(render(source, "comments.md").body).at_css("button.copy")

      assert_equal "bin/rails db:migrate\nbin/rails test", button["data-copy"]
    end
  end

  test "a block that opens by naming its file shows the file above the code" do
    text = "# Comments\n\n```ruby\n# app/models/comment.rb\nclass Comment\nend\n```\n\n" \
           "```erb\n<%# app/views/comments/_comment.html.erb %>\n<p>Hi</p>\n```\n"

    within_guides("comments.md" => text) do |source|
      ruby, erb = Nokogiri::HTML5.fragment(render(source, "comments.md").body).css(".code")

      assert_equal "app/models/comment.rb", ruby.at_css(".code-file").text
      assert_equal "class Comment\nend", ruby.at_css("button.copy")["data-copy"]
      assert_equal "class Comment\nend\n", ruby.at_css("pre code").text
      assert_equal "app/views/comments/_comment.html.erb", erb.at_css(".code-file").text
    end
  end

  test "a block that opens with any other comment keeps it" do
    text = "# Comments\n\n```ruby\n# a comment, not a file\nclass Comment\nend\n```\n"

    within_guides("comments.md" => text) do |source|
      block = Nokogiri::HTML5.fragment(render(source, "comments.md").body).at_css(".code")

      assert_nil block.at_css(".code-file")
      assert_includes block.at_css("pre code").text, "# a comment, not a file"
    end
  end

  test "a fence with no language is counted" do
    within_guides("comments.md" => "# Comments\n\n```\nplain\n```\n") do |source|
      assert_equal 1, render(source, "comments.md").unlabelled_fences
    end
  end

  test "a table sits in a wrapper that scrolls" do
    within_guides("comments.md" => "# Comments\n\n| a | b |\n|---|---|\n| 1 | 2 |\n") do |source|
      assert Nokogiri::HTML5.fragment(render(source, "comments.md").body).at_css(".table-wrapper > table")
    end
  end

  test "code in an HTML table is highlighted as a fenced block is" do
    table = <<~MD
      # Options

      ----------------------------------------

      <table>
      <tr><td>The option.
      <pre lang="ruby">has_auto_controller scope: -&gt; { Current.user }</pre></td></tr>
      </table>
    MD

    within_guides("options.md" => table) do |source|
      body = Nokogiri::HTML5.fragment(render(source, "options.md").body)

      assert_equal "ruby", body.at_css("td .code pre.highlight")["data-language"]
      assert_equal "has_auto_controller scope: -> { Current.user }", body.at_css("td pre code").text
      assert body.at_css("td pre code span"), "the code is highlighted"
    end
  end

  test "a link in HTML is rewritten and checked as a Markdown link is" do
    table = <<~MD
      # Options

      ----------------------------------------

      <table>
      <tr><td><a href="money.md#the-column">The column</a>, <a href="monie.md">a typo</a> and <code>href="kept.md"</code>.
      <pre lang="html">&lt;a href="code.md"&gt;</pre></td></tr>
      </table>

      Inline, <a href="comments.md">comments</a>.
    MD

    within_guides("options.md" => table) do |source|
      page = render(source, "options.md")
      body = Nokogiri::HTML5.fragment(page.body)

      assert_equal [ "money.html#the-column", "monie.md", "comments.html" ], body.css("a:not(.anchor)").map { |a| a["href"] }
      assert_equal [ "monie.md" ], page.broken_links
      assert_includes body.at_css("td pre code").text, %(href="code.md")
    end
  end
end
