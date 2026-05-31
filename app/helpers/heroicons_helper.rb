# frozen_string_literal: true

# Renders Heroicons (https://heroicons.com, MIT) inline as SVG. The full outline and
# solid sets are vendored under app/assets/heroicons/<variant>/<name>.svg and read at
# render time (memoized) — so every icon is available by name with no icon-font and no
# runtime dependency.
module HeroiconsHelper
  ICONS_ROOT = File.expand_path("../assets/heroicons", __dir__)

  # variant: :outline (default) or :solid. Size comes from css_class (e.g. "w-5 h-5")
  # or an inline `style:` passed through **attrs (see AutoComponentsHelper#icon).
  def heroicon(name, variant: :outline, css_class: "w-5 h-5", **attrs)
    inner = HeroiconsHelper.svg_inner(name, variant)
    return "" unless inner

    base = variant.to_sym == :solid ?
      { fill: "currentColor" } :
      { fill: "none", stroke: "currentColor", "stroke-width": "1.5" }

    tag.svg(inner, viewBox: "0 0 24 24", xmlns: "http://www.w3.org/2000/svg",
            "aria-hidden": "true", class: css_class, **base, **attrs)
  end

  # Inner markup (the <path>s) of a vendored icon, memoized. nil for unknown names.
  def self.svg_inner(name, variant)
    @cache ||= {}
    key = [variant.to_sym, name.to_s]
    return @cache[key] if @cache.key?(key)

    file = File.join(ICONS_ROOT, variant.to_s, "#{sanitize(name)}.svg")
    @cache[key] = File.exist?(file) ? (File.read(file)[%r{<svg[^>]*>(.*)</svg>}m, 1] || "").html_safe : nil
  end

  # Sorted icon names available for a variant (used by the design system page).
  def self.names(variant = :outline)
    Dir.glob(File.join(ICONS_ROOT, variant.to_s, "*.svg")).map { |f| File.basename(f, ".svg") }.sort
  end

  # Names are sometimes app- or param-supplied; never let one escape the icons dir.
  def self.sanitize(name)
    name.to_s.gsub(/[^a-z0-9\-]/i, "")
  end
end
