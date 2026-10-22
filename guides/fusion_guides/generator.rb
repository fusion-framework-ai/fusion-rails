# frozen_string_literal: true

module FusionGuides
  # Builds the site into the output directory and answers with what the linter found.
  # ONLY=policy,money renders those guides alone; the links of every guide are still checked.
  class Generator
    DIGESTED = %w[stylesheets javascripts].freeze

    # versions, from rake guides:site, fills the header's version menu: each version
    # of the site as { label:, path:, current: }. Without it the header shows the version.
    def initialize(source: SOURCE, templates: SOURCE, assets: ASSETS, output: ENV.fetch("GUIDES_OUTPUT", OUTPUT), version: FusionGuides.version, only: ENV["ONLY"], versions: [])
      @source = source
      @templates = templates
      @assets = assets
      @output = output
      @version = version
      @versions = versions
      @only = only.to_s.split(",").map(&:strip)
    end

    def generate
      catalogue = Catalogue.new(@source)
      linter = Linter.new(catalogue)
      guides = catalogue.entries.to_h { |entry| [ entry, Guide.new(entry.source) ] }
      pages = guides.to_h do |entry, guide|
        [ entry.url, Markdown.new(links: Links.new(catalogue: catalogue, source: entry.source)).render(guide) ]
      end

      FileUtils.rm_rf(@output)
      FileUtils.mkdir_p(@output)
      assets = copy_assets

      guides.each do |entry, guide|
        next unless wanted?(entry)

        view = View.new(catalogue: catalogue, assets: assets, version: @version, versions: @versions, entry: entry,
                        title: guide.title || entry.name, page: pages[entry.url])
        write entry.url, view.render(File.join(@templates, "guide.html.erb"), layout: layout)
      end
      index_entry, index_guide, index_page = index(catalogue)
      view = View.new(catalogue: catalogue, assets: assets, version: @version, versions: @versions, title: index_guide&.title, page: index_page)
      write "index.html", view.render(File.join(@templates, "index.html.erb"), layout: layout)

      findings = linter.unlisted + guides.flat_map do |entry, guide|
        linter.form(entry, guide, pages[entry.url]) + linter.links(entry, pages[entry.url], pages)
      end
      findings += linter.form(index_entry, index_guide, index_page) + linter.links(index_entry, index_page, pages) if index_entry
      findings
    end

    private
      # The index's copy, rendered and checked like a guide's.
      def index(catalogue)
        source = catalogue.index_source or return []
        entry = Catalogue::Entry.new("Fusion Rails Guides", "index.html", "", "", source, nil, false)
        guide = Guide.new(source)
        [ entry, guide, Markdown.new(links: Links.new(catalogue: catalogue, source: source)).render(guide) ]
      end

      def layout
        File.join(@templates, "layout.html.erb")
      end

      def wanted?(entry)
        @only.empty? || @only.any? { |prefix| entry.basename.start_with?(prefix) }
      end

      def write(name, html)
        File.write(File.join(@output, name), html)
      end

      # A stylesheet or script is named by its contents, so a browser never shows a page
      # with the stylesheet of the build before. Fonts and images keep their names: the
      # stylesheet names them.
      def copy_assets
        Dir.glob("**/*", base: @assets).select { |file| File.file?(File.join(@assets, file)) }.to_h do |file|
          target = DIGESTED.include?(file.split("/").first) ? digested(file) : file
          FileUtils.mkdir_p(File.dirname(File.join(@output, target)))
          FileUtils.cp(File.join(@assets, file), File.join(@output, target))
          [ file, target ]
        end
      end

      def digested(file)
        digest = Digest::MD5.file(File.join(@assets, file)).hexdigest[0, 12]
        file.sub(/(\.\w+)\z/, "-#{digest}\\1")
      end
  end

  def self.version
    load File.join(ROOT, "lib/fusion_rails/version.rb") unless defined?(::FusionRails::VERSION)
    ::FusionRails::VERSION
  end
end
