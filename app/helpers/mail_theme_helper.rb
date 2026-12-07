# frozen_string_literal: true

# The theme's colors and corners for an email's inline styles, from
# FusionRails::MailTheme: an email has no stylesheet to read them from.
module MailThemeHelper
  # How tall the logo stands in an email, whatever its shape: a wordmark sized by
  # width stands twice as tall as it should beside text, and a square mark half.
  MAIL_LOGO_HEIGHT = 32

  def mail_color(name, opacity: 1, on: nil)
    mail_theme.color(name, opacity: opacity, on: on)
  end

  def mail_radius(name)
    mail_theme.radius(name)
  end

  # The email's one action, as the theme's primary button.
  def mail_button(label, url)
    link_to label, url, style: "display:inline-block;padding:12px 28px;text-decoration:none;font-weight:600;font-size:14px;" \
      "background-color:#{mail_color(:primary)};color:#{mail_color(:primary_content)};" \
      "border:1px solid #{mail_color(:primary)};border-radius:#{mail_radius(:field)};"
  end

  # The attached logo, its width given too: Outlook ignores a height without one. Beside
  # the application's name it is decoration, so the name isn't read out twice.
  def mail_logo(alt: "")
    width, height = File.binread(FusionRails.logo_raster, 8, 16).unpack("NN")
    image_tag attachments["logo.png"].url, alt: alt,
      height: MAIL_LOGO_HEIGHT, width: (width * MAIL_LOGO_HEIGHT.to_f / height).round, style: "display:block;margin:0;border:0;"
  end

  private
    def mail_theme
      @mail_theme ||= FusionRails::MailTheme.for_application
    end
end
