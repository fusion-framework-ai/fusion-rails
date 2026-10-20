# Rails application template — applied by `rails new <app> -m fusion.rb`,
# which is what `fusion new <app>` runs.

# Fusion apps require Ruby 4.0+ — the gemspec enforces this at install
# time via required_ruby_version, but the template re-checks here so the
# failure is loud if anything bypasses the gemspec (e.g. someone invokes
# the template directly with `rails new -m fusion.rb`).
required_ruby = Gem::Requirement.new(">= 4.0")
unless required_ruby.satisfied_by?(Gem::Version.new(RUBY_VERSION))
  raise "fusion-rails requires Ruby 4.0 or newer (running #{RUBY_VERSION}). " \
        "Activate Ruby 4.0+ in this directory and re-run."
end

source_paths.unshift(__dir__)

# Step 6: gems (Bundler resolves these once the template returns)
gem "mission_control-jobs"
gem "letter_opener", group: :development
gem "dotenv-rails", groups: %i[development test]

# The platform. One repository carries every capability (auto-controller, change,
# comment, money, user, email tracking), the Claude Code skill that keeps the
# conventions with the code, and the agent layer as its own gem — bundled by
# default, because a fusion app's other half is the AI that pulls its levers.
# `fusion new APP_NAME --skip-agent` leaves it out.
# fusion-rails' railtie sets uuid primary keys as the generator default, which
# every migration below relies on. FUSION_RAILS_PATH points the app at a local
# checkout when the gem itself is being developed.
agent = ENV["FUSION_SKIP_AGENT"].blank?
if ENV["FUSION_RAILS_PATH"]
  gem "fusion-rails", path: ENV["FUSION_RAILS_PATH"]
  gem "fusion-agent", path: ENV["FUSION_RAILS_PATH"] if agent
else
  # From GitHub until the gems are published. In a Rails template `git` is the Thor
  # action (runs git commands), not the Gemfile DSL, so the source is attached
  # per-gem. The explicit branch keeps `bundle config local.fusion-rails` usable for
  # gem development.
  fusion_source = { github: "delivery-framework/fusion-rails", branch: "main" }
  gem "fusion-rails", **fusion_source
  gem "fusion-agent", **fusion_source if agent
end


# A placeholder, so .env ships with a working value; the application sets the
# real address before it sends mail.
mailer_from = ENV.fetch("MAILER_FROM_ADDRESS", "me@example.com")

after_bundle do
  # The Solid trio (queue, cache, cable) runs in the one database Dokku provides,
  # with a Postgres schema per connection: public for the app, solid_queue,
  # solid_cache and solid_cable for the stores. Each connection sees only its own
  # schema, so every schema dump is correctly scoped, `db:prepare` behaves as in
  # any Rails app, and moving a store to its own database later is a database.yml
  # edit, not a redesign. fusion-rails creates the schemas ahead of db:prepare /
  # db:migrate; nothing here has to.
  #
  # schema_search_path must stay single-schema on the Solid entries. Adding
  # ", public" would let that connection's dump see the primary tables again,
  # which is the cross-dump corruption this layout exists to kill. It also means
  # Solid tables can never depend on anything in public (extensions, functions) —
  # they don't, and must not start to.
  #
  # The Solid entries get small fixed pools: cache and cable hold a connection or
  # two each, and four connections × the web pool size is real memory on a small
  # Dokku Postgres.
  #
  # These edits run in after_bundle, once every rails-new installer (importmap,
  # tailwind, the solid trio) has finished — an earlier edit would abort those
  # installers or be overwritten by them.
  # SQLite needs none of this: rails new already gives each Solid store its own
  # file, and cable.yml's async adapter stands until fusion_system_tests:install.
  if options[:database] == "postgresql"
    gsub_file "config/database.yml",
      /^production:\n(?:[ \t].*\n|\n)*/,
      <<~YAML
        production:
          primary: &primary_production
            <<: *default
            url: <%= ENV["DATABASE_URL"] %>
            schema_search_path: public
          cache:
            <<: *primary_production
            schema_search_path: solid_cache
            migrations_paths: db/cache_migrate
            max_connections: 2
          queue:
            <<: *primary_production
            schema_search_path: solid_queue
            migrations_paths: db/queue_migrate
          cable:
            <<: *primary_production
            schema_search_path: solid_cable
            migrations_paths: db/cable_migrate
            max_connections: 2
      YAML

    # Development gets a cable connection too, so Action Cable can run on solid_cable
    # rather than async. The async adapter only delivers within one process, so a Turbo
    # broadcast from a background job never reaches the browser — which is most broadcasts
    # in an app that does its work in jobs, and it fails silently. Same database, its own
    # schema — mirroring production.
    gsub_file "config/database.yml",
      /^development:\n(?:[ \t].*\n|\n)*/,
      <<~YAML
        development:
          primary:
            <<: *default
            database: #{app_name}_development
            schema_search_path: public
          cable:
            <<: *default
            database: #{app_name}_development
            schema_search_path: solid_cable
            migrations_paths: db/cable_migrate
            max_connections: 2
      YAML

    # Match it in cable.yml. Test moves to the async adapter later, in
    # fusion_system_tests:install, so a browser test can see broadcasts.
    gsub_file "config/cable.yml",
      /^development:\n(?:[ \t].*\n|\n)*/,
      <<~YAML
        development:
          adapter: solid_cable
          connects_to:
            database:
              writing: cable
          polling_interval: 0.1.seconds
          message_retention: 1.day
      YAML
  end


  # The Solid stores' tables become ordinary migrations on their own connections.
  # Rails ships them as schema files, but db:prepare loads db/schema.rb for a
  # fresh database and only migrates an existing one — on a shared database the
  # store schemas would never load by either path. As migrations they run
  # exactly once per connection, tracked in that connection's schema, and a
  # Solid upgrade is a new migration rather than a schema reload.
  timestamp = Time.now.utc.strftime("%Y%m%d%H%M%S")
  %w[cache queue cable].each do |store|
    schema = File.read(File.join(destination_root, "db/#{store}_schema.rb"))
    body = schema
      .sub(/\AActiveRecord::Schema\[[\d.]+\]\.define\(version: \d+\) do\n/, "")
      .sub(/end\n\z/, "")
    create_file "db/#{store}_migrate/#{timestamp}_create_solid_#{store}_tables.rb", <<~RUBY
      class CreateSolid#{store.capitalize}Tables < ActiveRecord::Migration[#{Rails::VERSION::MAJOR}.#{Rails::VERSION::MINOR}]
        def change
      #{body.chomp}
        end
      end
    RUBY
  end

  # Step 5: db + auth. `generate` already stops the template when a generator
  # fails; `rails_command` does not, and a template that carries on past a failed
  # db step prints "Done" over an app that is not.
  rails_command "db:create", abort_on_failure: true
  generate "authentication", "--force"

  # Step 6: puma / development config. Rails already generates the
  # solid_cache/solid_queue production config (cache_store, queue_adapter,
  # connects_to); the production mailer is the application's to choose.
  append_to_file "config/puma.rb", %(\nplugin :solid_queue if ENV["SOLID_QUEUE_IN_PUMA"]\n)

  inject_into_file "config/environments/development.rb",
    after: "Rails.application.configure do\n" do
    <<~RUBY
      config.action_mailer.delivery_method = :letter_opener
      config.action_mailer.perform_deliveries = true
    RUBY
  end

  # Production sits behind a proxy that ends HTTPS. Rails treats every request as
  # HTTPS, redirects plain HTTP and marks its cookies secure, so the sign-in cookie
  # never travels unencrypted. The health check at /up comes over plain HTTP and is
  # left alone.
  production = "config/environments/production.rb"
  gsub_file production, "# config.assume_ssl = true", "config.assume_ssl = true"
  gsub_file production, "# config.force_ssl = true", "config.force_ssl = true"
  gsub_file production, "# config.ssl_options = {", "config.ssl_options = {"

  # The browser runs only scripts the application serves, so a script injected into
  # a page does not run. The policy applies in every environment, so the tests find
  # anything it blocks.
  copy_file "config/initializers/content_security_policy.rb", "config/initializers/content_security_policy.rb", force: true

  gsub_file "Procfile.dev", /^worker:.*\n/, "" if File.exist?("Procfile.dev")
  gsub_file "Procfile", /^worker:.*\n/, "" if File.exist?("Procfile")

  # Step 6a: CI reads fusion-rails from a private GitHub repository, so bundle install
  # needs a token there. rails new writes the workflow knowing nothing of it, so the
  # one line that connects them goes in here, or the first build fails at bundle
  # install. The env var name is Bundler's, derived from the host.
  if File.exist?(".github/workflows/ci.yml")
    inject_into_file ".github/workflows/ci.yml", before: "jobs:\n" do
      <<~YAML
        # fusion-rails comes from a private GitHub repository. Set the secret once with:
        #   gh secret set FUSION_GITHUB_TOKEN --body "x-access-token:<a token that can read it>"
        env:
          BUNDLE_GITHUB__COM: ${{ secrets.FUSION_GITHUB_TOKEN }}

      YAML
    end
  end

  # Step 6: env files
  inject_into_file ".gitignore", "!/.env.example\n", after: "/.env*\n"
  copy_file "env.example", ".env.example"
  # Active Record Encryption keys come from the environment like every other secret;
  # these are the development and test values, the form `db:encryption:init` prints.
  # Production sets its own.
  create_file ".env", <<~ENV
    MAILER_FROM_ADDRESS=#{mailer_from}
    ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY=#{SecureRandom.hex(32)}
    ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY=#{SecureRandom.hex(32)}
    ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT=#{SecureRandom.hex(32)}
  ENV

  # Step 7: the platform. One generator installs every capability in the order
  # that works — the ordering knowledge lives in fusion-rails, not here. No
  # domain models are created; the consuming skill / developer adds those once
  # the app is bootstrapped.
  generate "fusion_rails:install", "--force", *("--skip-claude-rules" if ENV["FUSION_SKIP_CLAUDE_RULES"].present?)
  rails_command "db:migrate", abort_on_failure: true
  # Whatever the installers left in db/seeds.rb. (fusion-agent's model roster
  # used to be here; RubyLLM's registry now seeds itself with the models in use.)
  rails_command "db:seed", abort_on_failure: true

  # routes + mission control
  route 'mount MissionControl::Jobs::Engine, at: "/jobs"'
  copy_file "config/initializers/mission_control.rb", "config/initializers/mission_control.rb"
  copy_file "app/controllers/mission_control_controller.rb", "app/controllers/mission_control_controller.rb"
  copy_file "test/integration/jobs_test.rb", "test/integration/jobs_test.rb"
  copy_file "test/integration/content_security_policy_test.rb", "test/integration/content_security_policy_test.rb"
  copy_file "test/lib/solid_layout_test.rb", "test/lib/solid_layout_test.rb" if options[:database] == "postgresql"

  say "\nDone. Next steps:", :green
  say "  cd #{app_name}"
  say "  claude          # open Claude Code in the new app"
  say "\nThen `bin/dev` and visit http://localhost:3000.", :green
end
