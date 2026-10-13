# frozen_string_literal: true

module FusionGuides
  # One guide's source, split where the page splits it: the title, the header that sits in
  # the band under it (the preamble), and the body.
  class Guide
    SEPARATOR = /^-{40,}\s*$/
    TITLE = /\A\s*# +(.+?)\s*$/

    attr_reader :path, :text

    def initialize(path, text = File.read(path))
      @path = path
      @text = text
    end

    def title
      text[TITLE, 1]
    end

    def separated?
      !separator.nil?
    end

    def header
      separated? ? untitled.lines[0...separator].join.strip : ""
    end

    def body
      separated? ? untitled.lines[(separator + 1)..].join.strip : untitled.strip
    end

    private
      def untitled
        text.sub(TITLE, "")
      end

      # The line the header ends on: the first line of dashes outside a code block.
      def separator
        return @separator if defined?(@separator)

        fenced = false
        @separator = untitled.lines.index do |line|
          fenced = !fenced if line.match?(Linter::FENCE)
          !fenced && line.match?(SEPARATOR)
        end
      end
  end
end
