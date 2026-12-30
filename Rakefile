# frozen_string_literal: true

require "bundler"
require "rake/testtask"

Rake::TestTask.new(:test) do |t|
  t.libs << "test"
  t.libs << "lib"
  # test/tmp holds generator output, which includes the test files the generators
  # install. Those belong to the app being generated, not to this suite, and so do
  # the tests in test/app/overlay. test/dummy and test/requests are the Rails half,
  # run below.
  t.test_files = FileList["test/**/*_test.rb"].exclude("test/tmp/**/*", "test/dummy/**/*", "test/requests/**/*", "test/app/**/*")
end

# Its own process: these boot the dummy Rails application, whose User the
# Rails-free suite's plain-Ruby User would collide with.
Rake::TestTask.new("test:requests") do |t|
  t.libs << "test"
  t.libs << "lib"
  t.test_files = FileList["test/requests/**/*_test.rb"]
end

# A command in another Gemfile's world: outside this process's bundle, in that
# directory, failing the task when it fails.
def unbundled_run(env, *command, chdir:)
  Bundler.with_unbundled_env { system(env, *command, chdir: chdir, exception: true) }
end

# The generated-app suite. Once per run the gem's own template is applied with
# `rails new` from this checkout and the app's own tests are run, the way railties
# tests the Rails app generator (railties/test/isolation/abstract_unit.rb). The app
# runs on test/app/Gemfile, which carries every gem `rails new` and the template add
# and takes both fusion gems from this checkout; the app's own Gemfile is written
# but never resolved. DB=postgresql runs it on Postgres instead of SQLite. (DATABASE
# is Rails' own switch for db: tasks, so it cannot be the harness's.) The app lives in
# tmp/, as Rails' does: test/tmp is the generator tests' destination and they clear it.
namespace :test do
  desc "Generate an app from lib/templates/fusion.rb into tmp/ and run its tests"
  task :app do
    root = __dir__
    app = File.join(root, "tmp/fusion_app")
    database = ENV.fetch("DB", "sqlite3")
    env = { "BUNDLE_GEMFILE" => File.join(root, "test/app/Gemfile"), "FUSION_RAILS_PATH" => root }
    run = ->(*command, chdir: root) { unbundled_run(env, *command, chdir: chdir) }

    rm_rf app
    mkdir_p File.dirname(app)
    # A previous run's databases would make the fresh migrations collide.
    %w[development test].each { |e| system("dropdb", "--if-exists", "fusion_app_#{e}") } if database == "postgresql"

    run.("bundle", "install", "--quiet")
    run.("bundle", "exec", "rails", "new", app, "-m", File.join(root, "lib/templates/fusion.rb"),
         "--database=#{database}", "--css=tailwind", "--force", "--no-rc")
    # The app has no model of its own, and comments need a record to be on. test/app/overlay
    # gives it one, with the system tests of the editor, which HTTP tests cannot reach.
    # Its lines are a nested index on a tab, for the system tests of search and of Table
    # and Card view. Its status is an enum, so its index has a filter.
    # A reminder's subject is polymorphic, so the reminders index draws a link inside its rows.
    run.("bin/rails", "generate", "model", "Invoice", "number:string", "status:integer", "--no-fixture", "--no-test-framework", chdir: app)
    run.("bin/rails", "generate", "model", "InvoiceLine", "invoice:references", "description:string", "--no-fixture", "--no-test-framework", chdir: app)
    run.("bin/rails", "generate", "model", "Reminder", "subject:references{polymorphic}", "note:string", "--no-fixture", "--no-test-framework", chdir: app)
    cp_r File.join(root, "test/app/overlay/."), app
    comment = File.join(app, "app/models/comment.rb")
    File.write(comment, File.read(comment).sub(/  # (has_nested_auto_controllers for_parents: )\[.*?\],\n  # /, "  \\1[ Invoice ],\n  "))
    run.("bin/rails", "db:migrate", chdir: app)
    # A task that follows db:prepare in the same command has to reach the app's own
    # database, not the "postgres" one db:create_solid_schemas connects to on the way.
    run.("bin/rails", "db:prepare", "db:fixtures:load", chdir: app) if database == "postgresql"
    run.("bin/rails", "test", chdir: app)
    run.("bin/rails", "test:system", chdir: app)
  end

  # fusion-agent's own suite, on its own Gemfile in its own directory: the gem's
  # Postgres-backed harness (see fusion-agent/test/test_helper.rb). Runs here so
  # `rake` from the root exercises both gems, and in CI as its own job.
  desc "Run fusion-agent's suite on its own Gemfile"
  task :agent do
    agent = File.join(__dir__, "fusion-agent")
    env = { "BUNDLE_GEMFILE" => File.join(agent, "Gemfile") }
    unbundled_run(env, "bundle", "install", "--quiet", chdir: agent)
    unbundled_run(env, "bundle", "exec", "rake", "test", chdir: agent)
  end
end

# The guides site. The generator is required inside the task, so a rake run that
# builds no guides loads none of it.
namespace :guides do
  build = lambda do
    require_relative "guides/fusion_guides"
    FusionGuides::Generator.new.generate.each { |finding| warn finding }
  end

  desc "Build the guides site into guides/output (ONLY=policy,money renders those alone)"
  task :generate do
    findings = build.call
    puts "Built guides/output/index.html, with #{findings.size} finding(s)."
  end

  # The site as deployed: edge from this checkout at /edge/, each minor release's
  # latest tag at /vMAJOR.MINOR/, and the latest release at the root. Before the
  # first release the root is edge. A tag counts once its GitHub release is published:
  # the tag is pushed first, and until then its gems are not on RubyGems. So the task
  # asks GitHub, with GH_TOKEN if it is set. Each version is built from its own guides and
  # pictures, in this checkout's layout, styles and scripts, so every version has the
  # same header and its version menu lists them all.
  desc "Build every version of the guides into guides/site"
  task :site do
    require "tmpdir"
    require_relative "guides/fusion_guides"
    site = File.join(__dir__, "guides/site")
    rm_rf site

    require "json"
    require "net/http"
    repository = ENV.fetch("GITHUB_REPOSITORY", "fusion-framework-ai/fusion-rails")
    request = Net::HTTP::Get.new(URI("https://api.github.com/repos/#{repository}/releases?per_page=100"))
    request["Authorization"] = "Bearer #{ENV['GH_TOKEN']}" if ENV["GH_TOKEN"]
    response = Net::HTTP.start(request.uri.host, request.uri.port, use_ssl: true) { |http| http.request(request) }
    abort "GitHub did not list the releases of #{repository}: #{response.code} #{response.message}." unless response.is_a?(Net::HTTPSuccess)
    published = JSON.parse(response.body).reject { |release| release["draft"] }.map { |release| release["tag_name"] }

    tags = (`git tag --list 'v*'`.split & published).filter_map { |tag| Gem::Version.new(tag.delete_prefix("v")) rescue nil }.reject(&:prerelease?)
    releases = tags.group_by { |version| version.segments.first(2) }.values.map(&:max).sort.reverse
    folder = ->(version) { "v#{version.segments.first(2).join('.')}" }
    menu = [ { label: "Edge", folder: "edge" } ] + releases.map { |version| { label: version.to_s, folder: folder.(version) } }

    generate = lambda do |root, current|
      Dir.mktmpdir do |assets|
        cp_r File.join(root, "guides/assets/."), assets
        %w[ stylesheets javascripts fonts ].each do |shared|
          rm_rf File.join(assets, shared)
          cp_r File.join(__dir__, "guides/assets", shared), assets
        end
        version = File.read(File.join(root, "lib/fusion_rails/version.rb"))[/^\s*VERSION = "([^"]+)"/, 1]
        versions = menu.map { |option| { label: option[:label], path: "/#{option[:folder]}/", current: option[:folder] == current } }
        FusionGuides::Generator.new(source: File.join(root, "guides/source"), assets: assets,
          output: File.join(site, current), version: version, only: nil, versions: versions).generate
      end
    end

    generate.(__dir__, "edge")
    releases.each do |version|
      Dir.mktmpdir do |tree|
        sh "git archive v#{version} guides fusion-agent/guides lib/fusion_rails/version.rb | tar -x -C #{tree}"
        generate.(tree, folder.(version))
      end
    end

    root = releases.first ? folder.(releases.first) : "edge"
    cp_r File.join(site, root, "."), site
    puts "Built guides/site: #{menu.map { |option| option[:folder] }.join(', ')}; the root is #{root}."
  end

  desc "Build the guides site and fail on any finding"
  task :lint do
    findings = build.call
    abort "#{findings.size} finding(s) in the guides." if findings.any?
    puts "Built guides/output/index.html, with no findings."
  end
end

# The gem's Tailwind safelist is built here, from this repository, and ships in the
# gem; the auto_controller generator copies it into an application. It is not a task
# an application has: there it would rewrite the installed gem.
namespace :auto_controller do
  desc "Rebuild the Tailwind safelist from this gem's views, helpers and JavaScript"
  task :safelist do
    sources = Dir[File.join(__dir__, "app/views/**/*.erb")] +
               Dir[File.join(__dir__, "app/helpers/**/*.rb")] +
               Dir[File.join(__dir__, "app/javascript/controllers/*.js")]
    target = File.join(__dir__, "lib/generators/auto_controller/templates/tailwind/fusion-auto-controller.html")

    body = sources.sort.map { |file| "#{File.read(file)}\n" }.join

    File.write(target, <<~HTML)
      <!--
        Tailwind safelist for fusion-rails.

        Tailwind finds utility classes by scanning source files, and this gem's views
        live outside the application it styles, so nothing in them would be generated.
        This file is those views, helpers and Stimulus controllers, concatenated, copied
        into the app by the auto_controller generator and never rendered. It exists only
        to be scanned.

        Built by `rake auto_controller:safelist` in the fusion-rails repository. Do not
        edit by hand: to take a newer copy, run bin/rails generate auto_controller.
      -->
      #{body}
    HTML

    puts "Wrote #{sources.size} sources to #{target.sub("#{__dir__}/", "")}"
  end
end

# Both gems, built from this checkout into pkg/ and installed on this machine, with
# the `fusion` command. Bundler's own gem tasks are not loaded: they know one gem, and
# their `rake release` would tag and push it from this machine.
require_relative "tasks/release"

desc "Build fusion-rails and fusion-agent into pkg/"
task :build do
  release = Release.new(__dir__)
  mkdir_p "pkg"
  Release::GEMS.each do |name, directory|
    sh "gem build #{name}.gemspec --output #{File.join(__dir__, release.gem_file(name))}", chdir: directory
  end
end

desc "Build both gems and install them on this machine"
task install: :build do
  release = Release.new(__dir__)
  sh "gem install #{Release::GEMS.keys.map { |name| release.gem_file(name) }.join(' ')}"
end

# A release starts with an edit to FUSION_VERSION. release:prepare names that version
# in both gems, release:draft tags it and drafts its GitHub release, and publishing
# the draft starts .github/workflows/release.yml, which runs release:push. Then
# release:next moves main on to the edge of the version after.
namespace :release do
  release = Release.new(__dir__)

  # FUSION_VERSION is the one change a release task starts from.
  ensure_clean = lambda do
    changes = `git status --porcelain`.lines.reject { |line| line.end_with?(" #{Release::VERSION_FILE}\n") }
    abort "The working tree has uncommitted changes." if changes.any?
  end

  desc "Name FUSION_VERSION as the release in both gems, date their changelogs, build them and commit"
  task :prepare do
    ensure_clean.call
    release.prepare
    Rake::Task[:build].invoke
    sh "git commit --all --message 'Release #{release.version}'"
  end

  desc "Tag the release, signed, and draft its GitHub release from the changelogs"
  task :draft do
    ensure_clean.call
    abort "#{Release::VERSION_FILE} holds #{release.version}, a prerelease. Only a release is tagged." if release.version.prerelease?
    abort "The gems are at #{release.versions.uniq.join(' and ')}, not #{release.version}. Run rake release:prepare." unless release.versions.uniq == [ release.version.to_s ]

    branch = `git branch --show-current`.strip
    abort "A release is tagged on main or a stable branch, not #{branch}." unless branch.match?(/\A(main|\d+-\d+-stable)\z/)
    sh "git fetch origin #{branch} --tags"
    abort "#{branch} is not at origin/#{branch}. Pull, or push, first." unless `git rev-parse HEAD` == `git rev-parse origin/#{branch}`
    abort "#{release.tag} exists already." unless `git tag --list #{release.tag}`.strip.empty?

    require "tempfile"
    Tempfile.create([ "notes", ".md" ]) do |notes|
      notes.write(release.notes)
      notes.flush
      sh "git tag --sign --message '#{release.tag} release' #{release.tag}"
      sh "git push origin #{release.tag}"
      sh "gh release create #{release.tag} --verify-tag --draft --title #{release.version} --notes-file #{notes.path}"
    end
  end

  # Run by the release workflow, with a RubyGems key that lasts fifteen minutes. A gem
  # RubyGems already holds at this version is passed over, so a run that pushed one gem
  # and then failed can be run again.
  desc "Build both gems and push them to RubyGems"
  task push: :build do
    require "net/http"
    Release::GEMS.each_key do |name|
      held = Net::HTTP.get_response(URI("https://rubygems.org/api/v2/rubygems/#{name}/versions/#{release.version}.json"))
      next puts("RubyGems holds #{name} #{release.version} already.") if held.is_a?(Net::HTTPSuccess)

      sh "gem push #{release.gem_file(name)}"
    end
  end

  # Run by the release workflow after release:push. RubyGems accepts a gem a little
  # before it lists it, and `bundle install` finds a gem only once it is listed.
  desc "Wait until RubyGems lists both gems at FUSION_VERSION and serves their files"
  task :await do
    require "net/http"
    listed = lambda do |name|
      index = Net::HTTP.get_response(URI("https://rubygems.org/info/#{name}"))
      file = Net::HTTP.start("rubygems.org", use_ssl: true) { |http| http.head("/gems/#{name}-#{release.version}.gem") }
      index.is_a?(Net::HTTPSuccess) && index.body.lines.any? { |line| line.start_with?("#{release.version} ") } && file.is_a?(Net::HTTPSuccess)
    end

    deadline = Time.now + Integer(ENV.fetch("WAIT", 300))
    waiting = Release::GEMS.keys
    loop do
      waiting = waiting.reject(&listed)
      break if waiting.empty?
      abort "RubyGems does not list #{waiting.join(' or ')} at #{release.version}." if Time.now > deadline

      sleep 10
    end
    puts "RubyGems lists #{Release::GEMS.keys.join(' and ')} at #{release.version}."
  end

  desc "Name FUSION_VERSION, the edge of the next release, in both gems, open their changelogs and commit"
  task :next do
    ensure_clean.call
    release.start
    sh "git commit --all --message 'Main is #{release.version}'"
  end
end

task default: [ :test, "test:requests", "test:app", "test:agent" ]
