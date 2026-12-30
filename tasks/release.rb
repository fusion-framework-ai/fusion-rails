# frozen_string_literal: true

require "date"
require_relative "../lib/fusion_rails/changelog"

# A release of the gems, for the `rake release:` tasks. FUSION_VERSION holds the one
# version they share. A release starts with an edit to that file, and every
# change made from it here is made to each gem.
class Release
  VERSION_FILE = "FUSION_VERSION"
  VERSION_FILES = %w[ lib/fusion_rails/version.rb fusion-agent/lib/fusion_agent/version.rb fusion-mcp/lib/fusion_mcp/version.rb ].freeze
  CHANGELOGS = { "fusion-rails" => "CHANGELOG.md", "fusion-agent" => "fusion-agent/CHANGELOG.md", "fusion-mcp" => "fusion-mcp/CHANGELOG.md" }.freeze
  # In the order they are pushed: fusion-agent and fusion-mcp require fusion-rails at its own version.
  GEMS = { "fusion-rails" => ".", "fusion-agent" => "fusion-agent", "fusion-mcp" => "fusion-mcp" }.freeze

  def initialize(root)
    @root = root
  end

  def version = Gem::Version.new(File.read(path(VERSION_FILE)).strip)
  def tag = "v#{version}"

  # The versions the gems' own files give.
  def versions = VERSION_FILES.map { |file| File.read(path(file))[/^\s*VERSION = "([^"]+)"/, 1] }

  def gem_file(name) = File.join("pkg", "#{name}-#{version}.gem")

  # Names FUSION_VERSION as the release in each gem and its changelog.
  def prepare(date = Date.today)
    raise ArgumentError, "#{VERSION_FILE} holds #{version}, a prerelease; set it to the number being released, such as 0.2.0" if version.prerelease?

    set_version
    changelogs.each_value { |changelog| changelog.release(version, date) }
  end

  # After a release, main is the edge of the next one.
  def start
    raise ArgumentError, "#{VERSION_FILE} holds #{version}; set it to the edge of the next release, such as 0.3.0.alpha" unless version.prerelease?

    set_version
    changelogs.each_value(&:open_unreleased)
  end

  # What the GitHub release says: each gem's changes in this version.
  def notes
    changelogs.map { |name, changelog| "## #{name}\n\n#{changelog.notes(version)}\n" }.join("\n")
  end

  private
    def set_version
      VERSION_FILES.each do |file|
        File.write(path(file), File.read(path(file)).sub(/^(\s*)VERSION = "[^"]+"/) { %(#{$1}VERSION = "#{version}") })
      end
    end

    def changelogs = CHANGELOGS.transform_values { |file| FusionRails::Changelog.new(path(file)) }
    def path(file) = File.join(@root, file)
end
