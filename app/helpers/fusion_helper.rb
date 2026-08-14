# Both Rails-free gems already in the dependency tree — required here because the
# gem's own Rails-free suite loads this file without Bundler.require.
require "redcarpet"
require "rails-html-sanitizer"

module FusionHelper
  # Returns a daisyUI color token for a status value. Delegates to the model
  # class if it defines self.status_color(status), otherwise returns :info.
  def status_color(klass, status)
    klass.respond_to?(:status_color) ? klass.status_color(status.to_s) : :info
  end

  # The sanitize default allowlist has no table tags, but Redcarpet renders tables —
  # without these the structure is stripped and the cells run together inline.
  MARKDOWN_TAGS = Rails::HTML5::SafeListSanitizer.allowed_tags + %w[table thead tbody tfoot tr th td]

  def markdown_to_html(text)
    return "".html_safe if text.blank?
    markdown = Redcarpet::Markdown.new(MarkdownRenderer.new(filter_html: true, safe_links_only: true),
      autolink: true, tables: true, fenced_code_blocks: true,
      strikethrough: true, no_intra_emphasis: true)
    sanitize(markdown.render(text), tags: MARKDOWN_TAGS)
  end

  # Autolinked URLs stay links; email addresses stay plain text — no mailto.
  class MarkdownRenderer < Redcarpet::Render::HTML
    def autolink(link, link_type)
      link_type == :email ? link : %(<a href="#{link}">#{link}</a>)
    end
  end
end
