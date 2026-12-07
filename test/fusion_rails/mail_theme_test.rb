# frozen_string_literal: true

require "test_helper"
require "fileutils"
require "fusion_rails/mail_theme"

# Email carries no stylesheet, and most mail clients read neither CSS variables nor
# oklch(), so an email's colors are the theme's, worked out to hex here.
class MailThemeTest < ActiveSupport::TestCase
  LIGHT_AND_DARK = <<~CSS
    @plugin "./vendor/daisyui-theme" {
      name: "light";
      default: true;
      --color-base-100: oklch(1 0 0);        /* #ffffff */
      --color-base-200: #f5f7f8;
      --color-base-content: oklch(0 0 0);
      --color-primary: oklch(.669 .218 37.6); /* #fd5108 */
      --radius-box: 0.375rem;
      --radius-field: 0rem;
    }
    @plugin "./vendor/daisyui-theme" {
      name: "dark";
      default: false;
      prefersdark: true;
      --color-base-100: oklch(.2 0 0);
    }
  CSS

  test "the light theme's colors, as hex, from oklch or hex" do
    theme = theme_from(LIGHT_AND_DARK)

    assert_equal "#ffffff", theme.color(:base_100), "the light block, never the dark one"
    assert_equal "#f5f7f8", theme.color(:base_200)
    assert_equal "#000000", theme.color(:base_content)
    assert_equal "#fd5109", theme.color(:primary)
  end

  test "a faint color is laid over the color under it, as a browser composites it" do
    assert_equal "#626363", theme_from(LIGHT_AND_DARK).color(:base_content, opacity: 0.6, on: :base_200)
  end

  test "corners in pixels" do
    theme = theme_from(LIGHT_AND_DARK)

    assert_equal "6px", theme.radius(:box)
    assert_equal "0px", theme.radius(:field)
  end

  test "a theme profile's tokens are read through the import that names it" do
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p File.join(dir, "themes")
      File.write File.join(dir, "themes/brand.css"), LIGHT_AND_DARK
      File.write File.join(dir, "themes.css"), %(@import "tailwindcss";\n@import "./themes/brand.css";\n)

      assert_equal "#fd5109", FusionRails::MailTheme.new(File.join(dir, "themes.css")).color(:primary)
    end
  end

  test "a token the theme leaves out is Fusion's own" do
    fusion = FusionRails::MailTheme.new(FusionRails::MailTheme::FUSION_THEMES)

    assert_equal fusion.color(:primary_content), theme_from(LIGHT_AND_DARK).color(:primary_content)
  end

  test "outside an application, the theme is Fusion's own" do
    assert_nil defined?(Rails.root), "this suite runs Rails-free; the branch under test needs it to stay that way"

    assert_equal "#ffffff", FusionRails::MailTheme.for_application.color(:primary_content)
    assert_equal "16px", FusionRails::MailTheme.for_application.radius(:field)
  end

  private
    def theme_from(css)
      Dir.mktmpdir do |dir|
        File.write File.join(dir, "themes.css"), css
        FusionRails::MailTheme.new(File.join(dir, "themes.css"))
      end
    end
end
