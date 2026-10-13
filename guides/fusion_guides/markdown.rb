# frozen_string_literal: true

module FusionGuides
  # Markdown to the HTML of a page. Redcarpet renders; a second pass over the result
  # numbers the headings, gives each its anchor, and lists the chapters.
  class Markdown
    EXTENSIONS = { no_intra_emphasis: true, fenced_code_blocks: true, autolink: true,
                   strikethrough: true, tables: true }.freeze

    Chapter = Struct.new(:number, :id, :title, :sections)
    Page = Struct.new(:header, :body, :chapters, :ids, :hrefs, :unlabelled_fences, :broken_links)

    def initialize(links:)
      @links = links
    end

    def render(guide)
      renderer = Renderer.new(links: @links)
      redcarpet = Redcarpet::Markdown.new(renderer, EXTENSIONS)

      header = Nokogiri::HTML5.fragment(redcarpet.render(guide.header))
      body = Nokogiri::HTML5.fragment(redcarpet.render(guide.body))
      chapters, ids = number(body)
      body.css("table").each { |table| table.wrap(%(<div class="table-wrapper"></div>)) }
      [ header, body ].each { |fragment| open_in_new_window(fragment) }

      Page.new(header.to_html, body.to_html, chapters, ids, hrefs_in(header, body),
               renderer.unlabelled_fences, @links.broken.dup)
    end

    # GitHub's rule, so an anchor written for the file on GitHub is the anchor on the site.
    def self.slug(text)
      text.strip.downcase.gsub(/[^\p{Word}\- ]/u, "").tr(" ", "-")
    end

    private
      def number(body)
        chapters = []
        taken = Hash.new(0)

        body.css("h2, h3, h4, h5").each do |heading|
          heading["id"] = unique(self.class.slug(heading.text), taken)
          label = label_for(heading, chapters)
          heading.inner_html = %(<a class="anchor" href="##{heading["id"]}">#{number_span(label)}#{heading.inner_html}</a>)
        end

        [ chapters, taken.keys ]
      end

      def label_for(heading, chapters)
        case heading.name
        when "h2"
          chapters << Chapter.new(chapters.size + 1, heading["id"], heading.inner_html, [])
          chapters.last.number.to_s
        when "h3"
          return unless (chapter = chapters.last)

          chapter.sections << Chapter.new("#{chapter.number}.#{chapter.sections.size + 1}", heading["id"], heading.inner_html, [])
          chapter.sections.last.number
        end
      end

      def number_span(label)
        label ? %(<span class="number">#{label}</span> ) : ""
      end

      def unique(slug, taken)
        id = taken.key?(slug) ? "#{slug}-#{taken[slug]}" : slug
        taken[slug] += 1
        taken[id] += 1 unless id == slug
        id
      end

      # A link to another site opens in a new window, so the guide stays open.
      def open_in_new_window(fragment)
        fragment.css("a[href]").each do |a|
          next unless a["href"].match?(%r{\Ahttps?://})

          a["target"] = "_blank"
          a["rel"] = "noopener"
        end
      end

      def hrefs_in(*fragments)
        fragments.flat_map { |fragment| fragment.css("a[href]:not(.anchor)").map { |a| a["href"] } }
      end
  end
end
