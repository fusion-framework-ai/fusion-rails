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

  gemspec = File.basename(__FILE__)
  spec.files = IO.popen(%w[git ls-files -z], chdir: __dir__, err: IO::NULL) do |ls|
    ls.readlines("\x0", chomp: true).reject do |f|
      (f == gemspec) ||
        f.start_with?(*%w[.git .github .claude .ruby-lsp Gemfile.lock test/ fusion-agent/])
    end
  end
  spec.bindir = "exe"
  spec.executables = spec.files.grep(%r{\Aexe/}) { |f| File.basename(f) }
  spec.require_paths = ["lib"]

  spec.add_dependency "rails", ">= 8.0"
  spec.add_dependency "importmap-rails"
  spec.add_dependency "propshaft"
  # The auto-controller's JSON templates. Every rails new app carries it already.
  spec.add_dependency "jbuilder"
  # FusionHelper's markdown.
  spec.add_dependency "redcarpet"
  spec.add_dependency "nokogiri"

  spec.add_development_dependency "rake"
end
