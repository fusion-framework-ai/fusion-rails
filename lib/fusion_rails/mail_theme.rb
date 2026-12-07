# frozen_string_literal: true

module FusionRails
  # The application's light theme, as the hex colors and pixel corners an email can
  # use. Email carries no stylesheet, and most mail clients read neither CSS variables
  # nor oklch(), so an email asks this for each value a page takes from the theme. A
  # rebrand of the theme then reaches the email with no template changed.
  class MailTheme
    THEMES = "app/assets/tailwind/themes.css"
    FUSION_THEMES = File.expand_path("../generators/auto_controller/templates/tailwind/themes.css", __dir__)

    # The application's, until it has no themes.css: then Fusion's own, which is
    # the theme a new application starts with.
    def self.for_application
      app_themes = Rails.root&.join(THEMES) if defined?(Rails.root)
      new(app_themes&.exist? ? app_themes.to_s : FUSION_THEMES)
    end

    def initialize(path)
      @tokens = light_tokens(expand(path))
      @fallback = path == FUSION_THEMES ? @tokens : light_tokens(expand(FUSION_THEMES))
    end

    # A color token, such as :base_200, as #rrggbb. With opacity, it is laid over
    # another token the way a browser composites text-base-content/60 over its page.
    def color(name, opacity: 1, on: nil)
      rgb = rgb(name)
      rgb = rgb.zip(rgb(on)).map { |fore, back| fore * opacity + back * (1 - opacity) } if on
      "#" + rgb.map { |channel| (channel.clamp(0, 1) * 255).round.to_s(16).rjust(2, "0") }.join
    end

    # A corner token, :box or :field, in pixels: a mail client's rem is not always 16px.
    def radius(name)
      value = token("radius-#{name}")
      rem = value[/\A([\d.]+)rem\z/, 1]
      rem ? "#{(rem.to_f * 16).round}px" : value
    end

    private
      def rgb(name)
        parse(token("color-#{name.to_s.tr("_", "-")}")) or
          parse(@fallback.fetch("color-#{name.to_s.tr("_", "-")}"))
      end

      def token(name)
        @tokens[name] || @fallback.fetch(name)
      end

      # The block daisyUI uses when nothing else is chosen: `default: true`.
      def light_tokens(css)
        block = css.scan(/@plugin\s+"[^"]*daisyui-theme"\s*\{([^}]*)\}/m).flatten.find { |body| body.match?(/default:\s*true/) }
        block.to_s.gsub(%r{/\*.*?\*/}m, "").scan(/--([\w-]+):\s*([^;]+);/).to_h { |name, value| [ name, value.strip ] }
      end

      # A theme profile is an @import of themes.css, so its tokens are in another file.
      def expand(path)
        File.read(path).gsub(/^@import\s+"(\.[^"]+)";/) { expand(File.expand_path($1, File.dirname(path))) }
      end

      def parse(value)
        case value
        when /\A#(\h{6})\z/ then $1.scan(/../).map { |pair| pair.hex / 255.0 }
        when /\A#(\h{3})\z/ then $1.chars.map { |digit| (digit * 2).hex / 255.0 }
        when /\Aoklch\(\s*([\d.]+)(%?)\s+([\d.]+)\s+([\d.]+)(?:deg)?\s*\)\z/
          oklch_to_srgb($1.to_f / ($2.empty? ? 1 : 100), $3.to_f, $4.to_f)
        end
      end

      # Björn Ottosson's OKLab matrices, then the sRGB transfer function.
      def oklch_to_srgb(lightness, chroma, hue)
        a = chroma * Math.cos(hue * Math::PI / 180)
        b = chroma * Math.sin(hue * Math::PI / 180)
        l, m, s = [ lightness + 0.3963377774 * a + 0.2158037573 * b,
                    lightness - 0.1055613458 * a - 0.0638541728 * b,
                    lightness - 0.0894841775 * a - 1.2914855480 * b ].map { |x| x**3 }
        [ 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
          -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
          -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s ].map do |linear|
          linear <= 0.0031308 ? 12.92 * linear : 1.055 * linear**(1 / 2.4) - 0.055
        end
      end
  end
end
