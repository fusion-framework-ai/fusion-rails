# frozen_string_literal: true

require "dummy_helper"

module Fusion::Mention; end
require File.expand_path("../../../lib/generators/fusion_mention/templates/models/fusion/mention/token.rb", __dir__)
require File.expand_path("../../../lib/generators/fusion_mention/templates/helpers/mentions_helper.rb", __dir__)

# Only the chips and links the helper writes become markup: text that is not marked
# safe is escaped, and HTML that is marked safe passes through.
class MentionsHelperTest < ActionView::TestCase
  include MentionsHelper

  test "text not marked safe is escaped" do
    html = substitute_mentions(%(<script>alert(1)</script> @[Nowhere:1 Jack]), visible_to: Object.new)

    assert_equal "&lt;script&gt;alert(1)&lt;/script&gt; Jack", html
    assert html.html_safe?
  end

  test "HTML marked safe passes through" do
    html = substitute_mentions("<p>Hello @[Nowhere:1 Jack]</p>".html_safe, visible_to: Object.new)

    assert_equal "<p>Hello Jack</p>", html
  end

  test "a deleted record whose label held square brackets reads as its label alone" do
    tag = Tag.create!(name: "Q3 [draft] plan")
    token = Fusion::Mention::Token.reference(tag)
    tag.destroy

    assert_equal "Q3 (draft) plan today", substitute_mentions("#{token} today", visible_to: Object.new)
  end
end
