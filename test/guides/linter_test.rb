require_relative "guides_test_helper"

class GuidesLinterTest < ActiveSupport::TestCase
  include GuidesTestHelper

  test "a guide in the format, with links that lead somewhere, has no findings" do
    within_guides { |source| assert_empty findings(source) }
  end

  test "a guide with no line of dashes is reported" do
    within_guides("money.md" => "# Money\n\n## Usage\n\nText.\n") do |source|
      messages = findings(source).map(&:message)

      assert messages.any? { |message| message.include?("no separator") }
    end
  end

  test "a guide marked work_in_progress is not held to the format" do
    within_guides("comments.md" => COMMENTS + "\n```\nplain\n```\n\nOne line\nand the next.\n") do |source|
      assert_empty findings(source)
    end
  end

  test "a fence with no language is reported" do
    within_guides("money.md" => GUIDE.sub("```ruby", "```")) do |source|
      assert_equal [ "has 1 code fence(s) with no language" ], findings(source).map(&:message)
    end
  end

  test "a paragraph broken across lines is reported with its line" do
    within_guides("money.md" => GUIDE.sub("Read the [comments guide]", "Read\nthe [comments guide]")) do |source|
      finding = findings(source).sole

      assert_equal "continues the line above: one paragraph is one line", finding.message
      assert_equal 14, finding.line
    end
  end

  test "lines inside a fence, a list and a table are not broken paragraphs" do
    text = GUIDE + "\n```ruby\none\ntwo\n```\n\n* a\n* b\n\n| a | b |\n|---|---|\n| 1 | 2 |\n"

    within_guides("money.md" => text) { |source| assert_empty findings(source) }
  end


  test "a link to an anchor the page does not have is reported, with the closest" do
    within_guides("money.md" => GUIDE.sub("#the-model", "#the-modle")) do |source|
      assert_match(/comments.html#the-modle.*Did you mean #the-model\?/, findings(source).sole.message)
    end
  end

  test "a broken link is reported in a guide marked work_in_progress too" do
    within_guides("comments.md" => COMMENTS + "\nSee [money](monie.md) and [here](#nowhere).\n") do |source|
      messages = findings(source).map(&:message)

      assert_equal 2, messages.size
      assert messages.any? { |message| message.include?("monie.md, which is not a file") }
      assert messages.any? { |message| message.include?("#nowhere") }
    end
  end

  test "a file the manifest does not list is reported" do
    within_guides("stray.md" => "# Stray\n") do |source|
      assert_equal [ "is not listed in documents.yaml" ], findings(source).map(&:message)
    end
  end

  private
    def findings(source)
      Dir.mktmpdir do |output|
        FusionGuides::Generator.new(source: source, output: output, version: "1.2.3", only: nil).generate
      end
    end
end
