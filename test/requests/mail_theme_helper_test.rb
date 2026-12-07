# frozen_string_literal: true

require "dummy_helper"

# An email's button and logo carry the theme in their own style attributes, as an
# email has no stylesheet.
class MailThemeHelperTest < ActionView::TestCase
  include MailThemeHelper

  Attachment = Struct.new(:url)

  test "the email's action is the theme's primary button, with the theme's corners" do
    theme = FusionRails::MailTheme.for_application
    button = mail_button("Accept invitation →", "https://example.com/accept")

    assert_includes button, %(href="https://example.com/accept")
    assert_includes button, "background-color:#{theme.color(:primary)};color:#{theme.color(:primary_content)};"
    assert_includes button, "border-radius:#{theme.radius(:field)};"
  end

  # The dummy draws no logo of its own, so this is the fusion mark, which is square.
  test "the logo stands at one height, with its width in proportion" do
    assert_dom_equal %(<img alt="" height="32" width="32" style="display:block;margin:0;border:0;" src="cid:logo">),
      mail_logo
  end

  private
    def attachments = { "logo.png" => Attachment.new("cid:logo") }
end
