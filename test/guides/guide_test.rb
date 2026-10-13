require_relative "guides_test_helper"

class GuidesGuideTest < ActiveSupport::TestCase
  include GuidesTestHelper

  test "a guide splits into title, header and body at the line of dashes" do
    guide = FusionGuides::Guide.new("money.md", GUIDE)

    assert_equal "Money", guide.title
    assert guide.separated?
    assert guide.header.start_with?("This guide covers money.")
    assert guide.header.end_with?("* How to declare an amount.")
    assert guide.body.start_with?("## Declaring an Amount")
  end

  test "a guide with no line of dashes is all body" do
    guide = FusionGuides::Guide.new("comments.md", COMMENTS)

    assert_equal "Comments", guide.title
    assert_not guide.separated?
    assert_equal "", guide.header
    assert guide.body.start_with?("## The Model")
  end

  test "a line of dashes in a code block is not the line of dashes" do
    guide = FusionGuides::Guide.new("output.md", "# Output\n\nIntro.\n\n```text\n#{"-" * 50}\n```\n")

    assert_not guide.separated?
    assert guide.body.start_with?("Intro.")
  end

  test "a table's rule is not the line of dashes" do
    guide = FusionGuides::Guide.new("table.md", "# Table\n\n| a | b |\n|---|---|\n| 1 | 2 |\n")

    assert_not guide.separated?
  end
end
