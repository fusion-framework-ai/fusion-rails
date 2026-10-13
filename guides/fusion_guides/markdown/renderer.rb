# frozen_string_literal: true

module FusionGuides
  class Markdown
    class Renderer < Redcarpet::Render::HTML
      CALLOUT = /\A(NOTE|TIP|WARNING)[.:]\s*/
      PROMPT = /^\$ /
      CONSOLE = %w[bash sh shell console].freeze
      LINKED = /(?<tag><(?:a|img)\s[^>]*?)\b(?<attribute>href|src)="(?<address>[^"]*)"/

      attr_reader :unlabelled_fences

      def initialize(links:)
        @links = links
        @unlabelled_fences = 0
        super()
      end

      def block_code(code, language)
        @unlabelled_fences += 1 if language.to_s.empty?
        lexer = lexer_for(language, code)
        highlighted = Rouge::Formatters::HTML.new.format(lexer.lex(code))

        <<~HTML
          <div class="code">
          <button type="button" class="copy" data-copy="#{CGI.escapeHTML(copied(code, language))}">Copy</button>
          <pre class="highlight" data-language="#{CGI.escapeHTML(lexer.tag)}"><code>#{highlighted}</code></pre>
          </div>
        HTML
      end

      # A fenced block cannot sit in a table cell, so a table that shows code is written
      # in HTML, with each example as <pre lang="ruby">. It is highlighted as a fenced
      # block is. A link or an image in the HTML is rewritten and checked as one written in
      # Markdown is.
      def block_html(html)
        html.gsub(%r{<pre lang="(?<language>[\w-]+)">(?<code>.*?)</pre>|#{LINKED}}m) do
          match = Regexp.last_match
          match[:language] ? block_code(CGI.unescapeHTML(match[:code]), match[:language]) : relinked(match)
        end
      end

      def raw_html(html)
        html.gsub(LINKED) { relinked(Regexp.last_match) }
      end

      def paragraph(text)
        if (kind = text[CALLOUT, 1])
          %(<div class="callout #{kind.downcase}"><p><strong>#{kind.capitalize}</strong> #{text.sub(CALLOUT, "")}</p></div>\n)
        else
          "<p>#{text}</p>\n"
        end
      end

      def link(href, title, content)
        attributes = %(href="#{CGI.escapeHTML(@links.rewrite(href).to_s)}")
        attributes += %( title="#{CGI.escapeHTML(title)}") if title
        "<a #{attributes}>#{content}</a>"
      end

      def image(href, title, alt)
        attributes = %(src="#{CGI.escapeHTML(@links.rewrite(href).to_s)}" alt="#{CGI.escapeHTML(alt.to_s)}")
        attributes += %( title="#{CGI.escapeHTML(title)}") if title
        "<img #{attributes}>"
      end

      private
        def relinked(match)
          %(#{match[:tag]}#{match[:attribute]}="#{CGI.escapeHTML(@links.rewrite(CGI.unescapeHTML(match[:address])).to_s)}")
        end

        def lexer_for(language, code)
          name = language.to_s
          return Rouge::Lexers::ConsoleLexer.new if CONSOLE.include?(name) && code.match?(PROMPT)

          (Rouge::Lexer.find(name) || Rouge::Lexers::PlainText).new
        end

        # What the button copies is what a reader pastes: the commands without their prompts
        # and without the output printed under them.
        def copied(code, language)
          return code.strip unless CONSOLE.include?(language.to_s) && code.match?(PROMPT)

          code.lines.grep(PROMPT).map { |line| line.sub(PROMPT, "").rstrip }.join("\n")
        end
    end
  end
end
