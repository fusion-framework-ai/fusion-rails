# frozen_string_literal: true

require "date"
require_relative "../lib/fusion_rails/changelog"

# Sets the version of both gems, and their changelogs, for `rake release:prepare` and
# `rake release:next`. The two gems are released together at one version, so every
# change here is made to both.
class Release
  VERSION_FILES = %w[ lib/fusion_rails/version.rb fusion-agent/lib/fusion_agent/version.rb ].freeze
  CHANGELOGS = %w[ CHANGELOG.md fusion-agent/CHANGELOG.md ].freeze

  def initialize(root)
    @root = root
  end

  def prepare(version, date = Date.today)
    version = Gem::Version.new(version)
    raise ArgumentError, "#{version} is a prerelease; release:prepare takes the number being released" if version.prerelease?

    set_version(version)
    changelogs.each { |changelog| changelog.release(version, date) }
  end

  # After a release, main is the edge of the next one.
  def start(version)
    version = Gem::Version.new(version)
    raise ArgumentError, "#{version} is a prerelease; release:next takes the next number, such as 0.3.0" if version.prerelease?

    set_version("#{version}.alpha")
    changelogs.each(&:open_unreleased)
  end

  def versions = VERSION_FILES.map { |file| File.read(path(file))[/^\s*VERSION = "([^"]+)"/, 1] }

  private
    def set_version(version)
      VERSION_FILES.each do |file|
        File.write(path(file), File.read(path(file)).sub(/^(\s*)VERSION = "[^"]+"/) { %(#{$1}VERSION = "#{version}") })
      end
    end

    def changelogs = CHANGELOGS.map { |file| FusionRails::Changelog.new(path(file)) }
    def path(file) = File.join(@root, file)
end
