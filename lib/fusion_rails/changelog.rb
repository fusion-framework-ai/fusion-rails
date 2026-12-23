# frozen_string_literal: true

module FusionRails
  # A gem's CHANGELOG.md. Its sections are `## Unreleased`, for what main holds, then
  # one `## 0.2.0 (2026-11-03)` for each release, newest first. A section lists its
  # changes, and under `### Upgrading`, the steps an application takes to move to it.
  class Changelog
    UNRELEASED = "Unreleased"
    NO_CHANGES = "* No changes."

    Section = Data.define(:version, :body) do
      def unreleased? = version == UNRELEASED
      def upgrading = body[/^### Upgrading\n(.*?)(?=^### |\z)/m, 1].to_s.strip
    end

    attr_reader :path

    def initialize(path)
      @path = path
    end

    def sections
      File.read(path).split(/^## /).drop(1).map do |section|
        heading, body = section.split("\n", 2)
        Section.new(heading[/\A\S+/], body.to_s)
      end
    end

    # The upgrading steps of every release after `from`, up to `to`, oldest first, as
    # [version, steps]. An application on edge cannot tell one commit from another by
    # version, so when `to` is a prerelease the unreleased steps come last.
    def upgrading(from:, to:)
      from, to = Gem::Version.new(from), Gem::Version.new(to)

      steps = sections.reject(&:unreleased?).select do |section|
        version = Gem::Version.new(section.version)
        version > from && version <= to
      end.reverse
      steps += sections.select(&:unreleased?) if to.prerelease?
      steps.reject { |section| section.upgrading.empty? }.map { |section| [ section.version, section.upgrading ] }
    end

    # Names the unreleased changes as the release. A gem with no change of its own
    # is still released, because the two gems share one version, and says so.
    def release(version, date)
      text = File.read(path)
      raise ArgumentError, "#{path} has no ## #{UNRELEASED} section" unless text.match?(/^## #{UNRELEASED}$/)

      heading = "## #{version} (#{date.iso8601})"
      heading += "\n\n#{NO_CHANGES}" if sections.find(&:unreleased?).body.strip.empty?
      File.write(path, text.sub(/^## #{UNRELEASED}$/, heading))
    end

    # The changes of one release, as its section lists them.
    def notes(version)
      section = sections.find { |candidate| candidate.version == version.to_s }
      raise ArgumentError, "#{path} has no ## #{version} section" unless section

      section.body.strip
    end

    # Opens the section for the changes after a release.
    def open_unreleased
      text = File.read(path)
      return if text.match?(/^## #{UNRELEASED}$/)

      File.write(path, text.sub(/^## /, "## #{UNRELEASED}\n\n## "))
    end
  end
end
