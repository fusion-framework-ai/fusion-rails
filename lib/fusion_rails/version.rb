# frozen_string_literal: true

module FusionRails
  VERSION = "0.1.0.alpha"
  MINIMUM_RUBY_VERSION = ">= 4.0"

  # Releases are numbered, but an application on edge takes main from GitHub, where
  # every commit until the next release carries the same .alpha version. The commit
  # names the build: `gem build` stamps it into the gemspec metadata, and this reads
  # it back, so `fusion -v` says which commit an installed CLI and its app template
  # came from.
  #
  # A checkout answers from git instead: running exe/fusion from the repo while a
  # gem is also installed would otherwise report the installed gem's commit while
  # executing the checkout's code.
  def self.build_revision
    root = File.expand_path("../..", __dir__)

    if File.directory?(File.join(root, ".git"))
      revision = IO.popen(%w[git rev-parse --short HEAD], chdir: root, err: IO::NULL, &:read).to_s.strip
      return "#{revision}+checkout" unless revision.empty?
    end

    Gem::Specification.find_by_name("fusion-rails").metadata["build_revision"]
  rescue StandardError
    nil
  end

  def self.version_string
    revision = build_revision
    revision ? "#{VERSION} (#{revision})" : VERSION
  end
end
