# frozen_string_literal: true

module FusionGuides
  # What a template can call. Templates are plain ERB, so anything that is not already
  # HTML goes through h.
  class View
    attr_reader :catalogue, :entry, :title, :page, :content, :versions

    def initialize(catalogue:, assets:, version:, versions: [], entry: nil, title: nil, page: nil)
      @catalogue = catalogue
      @assets = assets
      @version = version
      @versions = versions
      @entry = entry
      @title = title
      @page = page
    end

    def h(text)
      CGI.escapeHTML(text.to_s)
    end

    def asset_path(name)
      @assets.fetch(name)
    end

    def guides_by_section
      catalogue.sections
    end

    def version
      @version
    end

    def page_title
      entry && title ? "#{title} — Fusion Rails Guides" : "Fusion Rails Guides"
    end

    def render(template, layout:)
      @content = ERB.new(File.read(template), trim_mode: "-").result(binding)
      ERB.new(File.read(layout), trim_mode: "-").result(binding)
    end
  end
end
