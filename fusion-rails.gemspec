require_relative "lib/fusion_rails/version"

version = File.read(File.expand_path("FUSION_VERSION", __dir__)).strip
repository = "https://github.com/fusion-framework-ai/fusion-rails"

Gem::Specification.new do |spec|
  spec.name = "fusion-rails"
  spec.version = version
  spec.required_ruby_version = FusionRails::MINIMUM_RUBY_VERSION
  spec.authors = ["Craig Davidson"]
  spec.email = ["craig@fusionframework.ai"]
  spec.homepage = "https://fusionrails.org"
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

  spec.metadata = {
    "bug_tracker_uri"       => "#{repository}/issues",
    "changelog_uri"         => "#{repository}/blob/v#{version}/CHANGELOG.md",
    "documentation_uri"     => "https://guides.fusionrails.org/v#{version.split('.').first(2).join('.')}/",
    "source_code_uri"       => "#{repository}/tree/v#{version}",
    "rubygems_mfa_required" => "true"
  }

  # Every commit on main between two releases carries the same .alpha version, so
  # the build is stamped with its commit, which `fusion -v` reports. A build from a
  # dirty tree is marked: it is not the commit it names.
  revision = IO.popen(%w[git rev-parse --short HEAD], chdir: __dir__, err: IO::NULL, &:read).to_s.strip
  dirty = IO.popen(%w[git status --porcelain], chdir: __dir__, err: IO::NULL, &:read).to_s.strip != ""
  revision += "+dirty" if dirty
  spec.metadata["build_revision"] = revision unless revision.empty?

  gemspec = File.basename(__FILE__)
  spec.files = IO.popen(%w[git ls-files -z], chdir: __dir__, err: IO::NULL) do |ls|
    ls.readlines("\x0", chomp: true).reject do |f|
      (f == gemspec) ||
        f.start_with?(*%w[.git .github .claude .ruby-lsp Gemfile.lock RELEASING.md test/ tasks/ fusion-agent/ fusion-mcp/]) ||
        (f.start_with?("guides/") && !f.match?(%r{\Aguides/(README\.md|source/[^/]+\.(md|yaml))\z}))
    end
  end
  spec.bindir = "exe"
  spec.executables = spec.files.grep(%r{\Aexe/}) { |f| File.basename(f) }
  spec.require_paths = ["lib"]

  spec.add_dependency "rails", ">= 8.1"
  spec.add_dependency "importmap-rails"
  spec.add_dependency "propshaft"
  # The auto-controller's JSON templates. Every rails new app carries it already.
  spec.add_dependency "jbuilder"
  # FusionHelper's markdown.
  spec.add_dependency "redcarpet"
  # Sign in with Google, from 37signals. The sign-in page shows the button once the
  # app sets a Google client id; without one the gem does nothing visible.
  spec.add_dependency "google_sign_in", "~> 1.3"

  spec.add_development_dependency "rake"
  # The request suite boots test/dummy on an in-memory database, with a User that
  # has_secure_password.
  spec.add_development_dependency "sqlite3"
  spec.add_development_dependency "bcrypt"
  spec.add_development_dependency "turbo-rails"
  # The comment editor. The fusion_comment generator adds it to an application.
  spec.add_development_dependency "lexxy", "~> 1.0"
end
