# frozen_string_literal: true

module FusionGuides
  # What is wrong with the guides, as a list. The checks on a guide's form pass over a guide
  # marked work_in_progress; the checks on links pass over nothing.
  class Linter
    FENCE = /\A\s*(```|~~~)/
    # A line that opens a block of its own, so it can follow another line directly.
    BLOCK = /\A\s*([-*+] |\d+\. |\||>|#|<|```|~~~)/
    FORBIDDEN = {}.freeze

    def initialize(catalogue)
      @catalogue = catalogue
    end

    def unlisted
      @catalogue.unlisted.map { |path| Finding.new(relative(path), nil, "is not listed in documents.yaml") }
    end

    def form(entry, guide, page)
      return [] if entry.work_in_progress?

      path = relative(entry.source)
      findings = []
      findings << Finding.new(path, 1, "has no title: the first line is `# Title`") unless guide.title
      findings << Finding.new(path, nil, "has no separator: a line of 40 dashes ends the header") unless guide.separated?
      findings << Finding.new(path, nil, "has #{page.unlabelled_fences} code fence(s) with no language") if page.unlabelled_fences.positive?
      findings + lines(path, guide.text)
    end

    def links(entry, page, pages)
      path = relative(entry.source)
      broken = page.broken_links.map { |href| Finding.new(path, nil, "links to #{href}, which is not a file") }

      broken + page.hrefs.filter_map do |href|
        next if href.match?(Links::SCHEME) || !href.include?("#")

        url, fragment = href.split("#", 2)
        target = url.empty? ? page : pages[url]
        next if target.nil? || fragment.empty? || target.ids.include?(fragment)

        Finding.new(path, nil, "links to #{href}, and that page has no such anchor#{suggestion(fragment, target.ids)}")
      end
    end

    private
      def lines(path, text)
        findings = []
        fenced = false
        previous = ""

        preformatted = false

        text.each_line.with_index(1) do |line, number|
          if line.match?(FENCE)
            fenced = !fenced
          elsif preformatted
            preformatted = !line.include?("</pre>")
            next
          elsif line.include?("<pre") && !line.include?("</pre>")
            preformatted = true
          elsif !fenced
            FORBIDDEN.each { |word, fault| findings << Finding.new(path, number, fault) if line.include?(word) }
            findings << Finding.new(path, number, "continues the line above: one paragraph is one line") if continues?(previous, line)
          end
          previous = fenced || line.match?(FENCE) ? "" : line
        end

        findings
      end

      def continues?(previous, line)
        return false if previous.strip.empty? || line.strip.empty?
        return false if line.match?(BLOCK) || line.match?(Guide::SEPARATOR)

        !previous.match?(/\A\s*(\||#|<|>)/) && !previous.match?(Guide::SEPARATOR)
      end

      def suggestion(fragment, ids)
        closest = DidYouMean::SpellChecker.new(dictionary: ids).correct(fragment).first
        closest ? ". Did you mean ##{closest}?" : ""
      end

      def relative(path)
        path.delete_prefix("#{ROOT}/")
      end
  end
end
