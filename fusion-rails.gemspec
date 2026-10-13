require_relative "lib/fusion_rails/version"

Gem::Specification.new do |spec|
  spec.name = "fusion-rails"
  spec.version = FusionRails::VERSION
  spec.required_ruby_version = FusionRails::MINIMUM_RUBY_VERSION
  spec.authors = ["Craig Davidson"]
  spec.email = ["craigmdavidson@gmail.com"]
  spec.homepage = "https://github.com/delivery-framework/fusion-rails"
  spec.summary = "The Fusion Rails platform: one gem, one new-app command."
  spec.description = <<~DESC
    fusion-rails is the consolidated Fusion platform for Rails 8.1+ applications:
    auto-controller CRUD scaffolding, change tracking, comments, money, users and
    one-time passcodes, email tracking, install generators, and the Claude Code
    skill that carries the house conventions. `fusion new <app>` scaffolds a
    complete application on PostgreSQL, Tailwind, and the Solid trio (one
    database, a Postgres schema per Solid connection).
  DESC

  spec.license = "MIT"

  spec.metadata["homepage_uri"]    = spec.homepage
  spec.metadata["source_code_uri"] = spec.homepage

  # The version alone cannot identify a build while main is the distribution
  # channel: many commits share one number. Stamping the commit at build time is
  # what lets `fusion -v` name the exact one an installed CLI came from.
  # Uncommitted work gets marked: a build from a dirty tree is not the commit it
  # names, and an unmarked stamp would be the same lie the version number tells.
  revision = IO.popen(%w[git rev-parse --short HEAD], chdir: __dir__, err: IO::NULL, &:read).to_s.strip
  dirty = IO.popen(%w[git status --porcelain], chdir: __dir__, err: IO::NULL, &:read).to_s.strip != ""
  revision += "+dirty" if dirty
  spec.metadata["build_revision"] = revision unless revision.empty?

  gemspec = File.basename(__FILE__)
  spec.files = IO.popen(%w[git ls-files -z], chdir: __dir__, err: IO::NULL) do |ls|
    ls.readlines("\x0", chomp: true).reject do |f|
      (f == gemspec) ||
        f.start_with?(*%w[.git .github .claude .ruby-lsp Gemfile.lock test/ fusion-agent/]) ||
        (f.start_with?("guides/") && !f.match?(%r{\Aguides/(README\.md|source/[^/]+\.(md|yaml))\z}))
    end
  end
  spec.bindir = "exe"
  spec.executables = spec.files.grep(%r{\Aexe/}) { |f| File.basename(f) }
  spec.require_paths = ["lib"]

  spec.add_dependency "rails", ">= 8.1"
  # json 3.0 (2026-09-07) takes parse options as keywords only, and Active Support
  # 8.1.3.1 still hands JSON.parse a positional hash, so ActiveSupport::JSON.decode
  # raises ArgumentError — and with it every jsonb read, JSON request body, and
  # signed or encrypted cookie. Rails fixed the call (rails/rails#58601, on
  # 8-1-stable since 2026-08-28) but has not released it; drop this cap once
  # Rails 8.1.4 is out.
  spec.add_dependency "json", "< 3"
  spec.add_dependency "importmap-rails"
  spec.add_dependency "propshaft"
  # The auto-controller's JSON templates. Every rails new app carries it already.
  spec.add_dependency "jbuilder"
  # FusionHelper's markdown.
  spec.add_dependency "redcarpet"
  spec.add_dependency "nokogiri"

  spec.add_development_dependency "rake"
  # The request suite boots test/dummy on an in-memory database, with a User that
  # has_secure_password.
  spec.add_development_dependency "sqlite3"
  spec.add_development_dependency "bcrypt"
  spec.add_development_dependency "turbo-rails"
end
