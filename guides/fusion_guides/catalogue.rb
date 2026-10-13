# frozen_string_literal: true

module FusionGuides
  # documents.yaml, read: the sections in order, and each guide with the file it is written in.
  class Catalogue
    class Invalid < StandardError; end

    Section = Struct.new(:name, :entries)

    Entry = Struct.new(:name, :url, :description, :summary, :source, :section, :work_in_progress) do
      def work_in_progress?
        work_in_progress ? true : false
      end

      def basename
        File.basename(url, ".html")
      end
    end

    attr_reader :sections, :directory

    def initialize(directory)
      @directory = directory
      @sections = YAML.load_file(File.join(directory, "documents.yaml")).map do |section|
        Section.new(section.fetch("name"), []).tap do |built|
          section.fetch("documents").each { |document| built.entries << entry_from(document, built.name) }
        end
      end
      validate
    end

    def entries
      sections.flat_map(&:entries)
    end

    def entry_for(path)
      by_source[File.expand_path(path)]
    end

    # index.md is the copy of the index page, not a guide, so it is never listed.
    def index_source
      path = File.join(directory, "index.md")
      path if File.file?(path)
    end

    def unlisted
      Dir.glob(File.join(directory, "*.md")).sort.reject { |path| entry_for(path) || path == index_source }
    end

    private
      def entry_from(document, section)
        url = document.fetch("url")
        source = document.fetch("source", "#{File.basename(url, ".html")}.md")
        description = document.fetch("description").strip
        Entry.new(document.fetch("name"), url, description, document.fetch("summary", description).strip,
                  File.expand_path(source, directory), section, document["work_in_progress"])
      end

      def by_source
        @by_source ||= entries.to_h { |entry| [ entry.source, entry ] }
      end

      def validate
        repeated = entries.map(&:url).tally.select { |_, count| count > 1 }.keys
        raise Invalid, "documents.yaml lists #{repeated.join(", ")} more than once" if repeated.any?

        missing = entries.reject { |entry| File.file?(entry.source) }
        raise Invalid, "documents.yaml lists a guide with no file: #{missing.map(&:source).join(", ")}" if missing.any?
      end
  end
end
