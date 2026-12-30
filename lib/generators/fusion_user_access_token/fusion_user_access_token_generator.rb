# frozen_string_literal: true

require "generators/fusion_rails/kept_migrations"
require "generators/fusion_rails/user_concerns"

# A user issues access tokens to API clients, and a bearer token signs a JSON request
# in. Runs after fusion_user: it hangs the tokens off that User and patches the
# Authentication concern and Current that `rails generate authentication` wrote and
# fusion_user left alone. Every step is safe to run again.
class FusionUserAccessTokenGenerator < Rails::Generators::Base
  include FusionRails::UserConcerns
  include Rails::Generators::Migration
  include FusionRails::KeptMigrations

  source_root File.expand_path("templates", __dir__)

  def self.next_migration_number(dirname)
    next_migration_number = current_migration_number(dirname) + 1
    ActiveRecord::Migration.next_migration_number(next_migration_number)
  end

  # Before anything is written: the three files this generator patches are there
  # and are as Rails and fusion_user left them, or nothing happens at all.
  def refuse_unless_the_files_are_as_rails_wrote_them
    %w[ app/models/user.rb app/models/current.rb app/controllers/concerns/authentication.rb ].each do |path|
      next if File.exist?(File.join(destination_root, path))

      raise Thor::Error, "#{path} is missing. Run `rails generate authentication` and `rails generate fusion_user` first."
    end

    rewritable? "app/models/current.rb", CURRENT_REWRITES, done_when: "attribute :user"
    unless rewritable? "app/controllers/concerns/authentication.rb", AUTHENTICATION_REWRITES, done_when: "authenticate_by_bearer_token"
      rewritable? "app/controllers/concerns/authentication.rb", self.class.access_token_lookup_rewrites, done_when: "find_access_token_by_authorization_header", written_by: "an earlier fusion_user_access_token"
    end
  end

  def copy_access_token_model
    copy_file "models/user/access_token.rb", "app/models/user/access_token.rb"
  end

  def copy_access_token_migration
    return if Dir.glob(File.join(destination_root, "db/migrate/*_create_user_access_tokens.rb")).any?

    migration_template "migrations/create_user_access_tokens.rb", "db/migrate/create_user_access_tokens.rb"
  end

  # A token is another way in, so it sits with the others in User::Authenticatable,
  # or in User itself for an app from before the concerns.
  def inject_access_tokens_association
    return if user_declares?("has_many :access_tokens")

    association = "has_many :access_tokens, class_name: \"User::AccessToken\", dependent: :destroy\n"
    if File.exist?(File.join(destination_root, "app/models/user/authenticatable.rb"))
      inject_into_file "app/models/user/authenticatable.rb", "    #{association}", after: /has_many :sessions.*\n/
    else
      inject_into_file USER_MODEL, "  #{association}", after: /class User < ApplicationRecord\n/
    end
  end

  def copy_oauth_model_and_migration
    copy_file "models/user/oauth.rb", "app/models/user/oauth.rb"
    return if Dir.glob(File.join(destination_root, "db/migrate/*_create_user_oauths.rb")).any?

    migration_template "migrations/create_user_oauths.rb", "db/migrate/create_user_oauths.rb"
  end

  def inject_oauths_association
    return if user_declares?("has_many :oauths")

    association = "has_many :oauths, class_name: \"User::Oauth\", dependent: :destroy\n"
    if File.exist?(File.join(destination_root, "app/models/user/authenticatable.rb"))
      inject_into_file "app/models/user/authenticatable.rb", "    #{association}", after: /has_many :access_tokens.*\n/
    else
      inject_into_file USER_MODEL, "  #{association}", after: /has_many :access_tokens.*\n/
    end
  end

  CURRENT_REWRITES = {
    "  delegate :user, to: :session, allow_nil: true\n" =>
      "  attribute :user\n\n  def user\n    super || session&.user\n  end\n"
  }.freeze

  # The lines are quoted from railties' authentication template, so a Rails upgrade
  # that moves them shows up in this generator's test.
  AUTHENTICATION_REWRITES = {
    "    def authenticated?\n      resume_session\n    end\n" =>
      "    def authenticated?\n      bearer_request? ? Current.user.present? : resume_session\n    end\n",

    "      resume_session || request_authentication\n" =>
      "      if bearer_request?\n        authenticate_by_bearer_token || request_http_token_authentication\n      else\n        resume_session || request_authentication\n      end\n",

    "    def request_authentication\n      session[:return_to_after_authenticating] = request.url\n" =>
      "    def request_authentication\n      return request_http_token_authentication if request.format.symbol.in?(%i[ json jsonapi ])\n\n      session[:return_to_after_authenticating] = request.url\n"
  }.freeze

  # An application that ran this generator before 0.2 has this method, with no lookup of its own.
  EARLIER_AUTHENTICATE_BY_BEARER_TOKEN = <<-RUBY
    def authenticate_by_bearer_token
      @authenticated_by_bearer_token ||= authenticate_with_http_token do |token, _options|
        access_token = User::AccessToken.find_by(token: token)
        next unless access_token&.allows?(request.request_method)

        Current.user = access_token.user
        true
      end
    end
  RUBY

  def self.access_token_lookup_rewrites
    methods = File.read(File.join(source_root, "controllers/concerns/authentication_bearer_methods.rb"))
    { EARLIER_AUTHENTICATE_BY_BEARER_TOKEN => methods[/^    def authenticate_by_bearer_token\n.*?^    def find_access_token_by_authorization_header\n.*?^    end\n/m] }
  end

  # A browser's user is its session's. A token's user has no session, so Current
  # holds a user in its own right and reads the session's only when nothing set one.
  def patch_current_for_a_user_without_a_session
    rewrite "app/models/current.rb", CURRENT_REWRITES, done_when: "attribute :user"
  end

  # Three lines of Rails' concern change and a block of methods joins it.
  def patch_authentication_for_bearer_tokens
    concern = "app/controllers/concerns/authentication.rb"
    if rewrite(concern, AUTHENTICATION_REWRITES, done_when: "authenticate_by_bearer_token")
      inject_into_file concern, File.read(File.join(self.class.source_root, "controllers/concerns/authentication_bearer_methods.rb")),
        before: /^end\s*\z/
    else
      rewrite concern, self.class.access_token_lookup_rewrites, done_when: "find_access_token_by_authorization_header", written_by: "an earlier fusion_user_access_token"
    end
  end

  def copy_access_tokens_controller
    copy_file "controllers/user/access_tokens_controller.rb", "app/controllers/user/access_tokens_controller.rb"
    copy_file "controllers/user/oauths_controller.rb", "app/controllers/user/oauths_controller.rb"
    directory "controllers/user/oauth", "app/controllers/user/oauth"
  end

  def copy_views
    copy_file "views/user/access_tokens/index.html.erb", "app/views/user/access_tokens/index.html.erb"
    copy_file "views/user/access_tokens/new.html.erb", "app/views/user/access_tokens/new.html.erb"
    copy_file "views/user/oauths/new.html.erb", "app/views/user/oauths/new.html.erb"
    copy_file "views/user/oauths/error.html.erb", "app/views/user/oauths/error.html.erb"
  end

  # Below the engine mounts an app keeps at the top of the file, beside the CRUD the
  # auto-controller draws. Only a routes file with no auto-controller falls back to
  # the top.
  def inject_access_tokens_route
    routes = File.read(File.join(destination_root, "config/routes.rb"))
    return if routes.include?("resources :access_tokens")

    block = "  namespace :user do\n    resources :access_tokens, only: [ :index, :new, :create, :destroy ]\n  end\n"

    if routes.include?("AutoController.draw_routes")
      inject_into_file "config/routes.rb", block, before: /^[ \t]*AutoController\.draw_routes/
    else
      inject_into_file "config/routes.rb", block, after: "Rails.application.routes.draw do\n"
    end
  end

  # The two documents are at the root, where an OAuth client looks for them.
  def inject_oauth_routes
    routes = File.read(File.join(destination_root, "config/routes.rb"))
    return if routes.include?("resource :oauth")

    block = <<-RUBY
  namespace :user do
    resource :oauth, only: [ :new, :create, :destroy ] do
      resource :access_token, only: :create, module: :oauth
    end
  end
  get ".well-known/oauth-authorization-server", to: "user/oauth/authorization_servers#show", format: false
  get ".well-known/oauth-protected-resource(/*path)", to: "user/oauth/protected_resources#show", as: :oauth_protected_resource, format: false
    RUBY

    inject_into_file "config/routes.rb", block, after: /  namespace :user do\n    resources :access_tokens.*\n  end\n/
  end

  def copy_tests
    copy_file "test/models/user/access_token_test.rb", "test/models/user/access_token_test.rb"
    copy_file "test/controllers/user/access_tokens_controller_test.rb", "test/controllers/user/access_tokens_controller_test.rb"
    copy_file "test/fixtures/user/access_tokens.yml", "test/fixtures/user/access_tokens.yml"
    copy_file "test/controllers/user/oauths_controller_test.rb", "test/controllers/user/oauths_controller_test.rb"
  end

  private
    # Every line is found before any is changed, so a file this generator does not
    # recognise — edited by hand, or written by a Rails this generator does not
    # know — is left whole and named, rather than half rewritten. Returns false
    # when the file was patched on an earlier run.
    def rewritable?(path, rewrites, done_when:, written_by: "rails generate authentication")
      content = File.read(File.join(destination_root, path))
      return false if content.include?(done_when)

      missing = rewrites.keys.reject { |target| content.include?(target) }
      if missing.any?
        raise Thor::Error, "#{path} is not as #{written_by} wrote it, so nothing was written. " \
                           "Could not find:\n\n#{missing.join("\n")}\nApply the change by hand, or restore the file and run again."
      end

      true
    end

    def rewrite(path, rewrites, done_when:, **options)
      return false unless rewritable?(path, rewrites, done_when: done_when, **options)

      rewrites.each { |from, to| gsub_file path, from, to }
      true
    end
end
