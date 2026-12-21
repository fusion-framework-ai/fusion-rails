# frozen_string_literal: true

module FusionGuides
  # A link is written as a path from the file it is in, so it works on GitHub and on disk.
  # On the site a guide becomes its page, an image under guides/assets keeps its place
  # beside the page, and any other file of the repository becomes its address on GitHub.
  class Links
    SCHEME = /\A[a-z][a-z0-9+.-]*:/i

    attr_reader :broken

    def initialize(catalogue:, source:, root: ROOT, assets: ASSETS, repository_url: FusionGuides.repository_url)
      @catalogue = catalogue
      @source = source
      @root = root
      @assets = assets
      @repository_url = repository_url
      @broken = []
    end

    def rewrite(href)
      return href if href.nil? || href.start_with?("#") || href.match?(SCHEME)

      path, fragment = href.split("#", 2)
      target = File.expand_path(path, File.dirname(@source))

      if (entry = @catalogue.entry_for(target))
        [ entry.url, fragment ].compact.join("#")
      elsif File.exist?(target) && target.start_with?("#{@assets}/")
        target.delete_prefix("#{@assets}/")
      elsif File.exist?(target) && target.start_with?("#{@root}/")
        repository_address(target, fragment)
      else
        @broken << href
        href
      end
    end

    private
      def repository_address(target, fragment)
        kind = File.directory?(target) ? "tree" : "blob"
        [ "#{@repository_url}/#{kind}/#{FusionGuides.repository_ref}/#{target.delete_prefix("#{@root}/")}", fragment ].compact.join("#")
      end
  end

  def self.repository_url
    ENV.fetch("GUIDES_REPOSITORY_URL", "https://github.com/fusion-framework-ai/fusion-rails")
  end

  def self.repository_ref
    ENV.fetch("GUIDES_REPOSITORY_REF", "main")
  end
end
