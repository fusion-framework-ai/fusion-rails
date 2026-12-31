# frozen_string_literal: true

require 'test_helper'
# The generator stamps a migration, so this file needs the constant the rest of the
# suite deliberately runs without.
require 'active_record'
require 'rails/generators'
require 'rails/generators/testing/behavior'
require 'rails/generators/testing/assertions'
require 'rails/generators/rails/authentication/authentication_generator'
require 'generators/fusion_user_access_token/fusion_user_access_token_generator'

class FusionUserAccessTokenGeneratorTest < Rails::Generators::TestCase
  tests FusionUserAccessTokenGenerator
  destination File.expand_path('../tmp', __dir__)

  DUMMY = File.expand_path('../dummy', __dir__)

  setup do
    prepare_destination
    write_authentication_scaffold
  end

  test 'copies the token model, its page, its tests and a migration' do
    run_generator

    assert_file 'app/models/user/access_token.rb', /has_secure_token :token/
    assert_file 'app/controllers/user/access_tokens_controller.rb', /Current\.user\.access_tokens/
    assert_file 'app/views/user/access_tokens/index.html.erb', /flash\[:access_token\]/
    assert_file 'app/views/user/access_tokens/new.html.erb'
    assert_file 'test/models/user/access_token_test.rb'
    assert_file 'test/controllers/user/access_tokens_controller_test.rb'
    assert_file 'test/fixtures/user/access_tokens.yml'
    assert_migration 'db/migrate/create_user_access_tokens.rb', /add_index :user_access_tokens, :token, unique: true/
  end

  test 'copies the OAuth record, its authorization page, its test and a migration' do
    run_generator

    assert_file 'app/controllers/api_controller.rb', /class ApiController < ActionController::API/
    assert_file 'app/models/user/oauth.rb', /has_secure_token :code/
    assert_file 'app/models/user/oauth/client_metadata.rb', /def lists_redirect_uri\?/
    assert_file 'app/models/user/oauth/client_metadata/fetchable.rb', /def fetch_by_id!/
    assert_file 'app/controllers/user/oauths_controller.rb', /redirect_to_client code: @oauth\.code/
    assert_file 'app/controllers/user/oauth/access_tokens_controller.rb', /User::AccessToken\.from_oauth/
    assert_file 'app/controllers/user/oauth/authorization_servers_controller.rb'
    assert_file 'app/controllers/user/oauth/protected_resources_controller.rb'
    assert_file 'app/views/user/oauths/new.html.erb', /Authorize <%= @oauth\.client_name %>/
    assert_file 'app/views/user/oauths/error.html.erb'
    assert_file 'test/controllers/user/oauths_controller_test.rb'
    assert_migration 'db/migrate/create_user_oauths.rb', /add_index :user_oauths, :code, unique: true/
    assert_file 'app/models/user.rb', /has_many :oauths, class_name: "User::Oauth", dependent: :destroy/
    assert_file 'config/routes.rb' do |routes|
      assert_operator routes.index('resource :oauth'), :<, routes.index('AutoController.draw_routes')
      assert_includes routes, 'get ".well-known/oauth-protected-resource(/*path)", to: "user/oauth/protected_resources#show", as: :oauth_protected_resource, format: false'
    end
  end

  test 'the user gets its tokens and the route sits above the auto-controller routes' do
    run_generator

    assert_file 'app/models/user.rb', /has_many :access_tokens, class_name: "User::AccessToken", dependent: :destroy/
    assert_file 'config/routes.rb' do |routes|
      assert_operator routes.index('resources :access_tokens'), :<, routes.index('AutoController.draw_routes')
      assert_operator routes.index('mount'), :<, routes.index('resources :access_tokens')
    end
  end

  # The patched files are what test/dummy runs its request suite against. Byte
  # equality keeps the two from drifting: change one and this test names the other.
  test 'the patched concern, Current and model are what the dummy app runs' do
    run_generator

    %w[
      app/controllers/concerns/authentication.rb
      app/models/current.rb
      app/models/user/access_token.rb
      app/controllers/api_controller.rb
      app/models/user/oauth.rb
      app/models/user/oauth/client_metadata.rb
      app/models/user/oauth/client_metadata/fetchable.rb
      app/controllers/user/access_tokens_controller.rb
      app/controllers/user/oauths_controller.rb
      app/controllers/user/oauth/access_tokens_controller.rb
      app/controllers/user/oauth/authorization_servers_controller.rb
      app/controllers/user/oauth/protected_resources_controller.rb
      app/views/user/oauths/new.html.erb
      app/views/user/oauths/error.html.erb
      app/views/user/access_tokens/index.html.erb
      app/views/user/access_tokens/new.html.erb
    ].each do |path|
      assert_equal File.read(File.join(DUMMY, path)), File.read(File.join(destination_root, path)), path
    end
  end

  test 'the three lines Rails wrote are the three lines rewritten' do
    run_generator

    assert_file 'app/controllers/concerns/authentication.rb' do |concern|
      assert_match(/def authenticated\?\n\s+bearer_request\? \? Current\.user\.present\? : resume_session/, concern)
      assert_match(/if bearer_request\?\n\s+authenticate_by_bearer_token \|\| request_http_token_authentication\n\s+else\n\s+resume_session \|\| request_authentication/, concern)
      assert_match(/def request_authentication\n\s+return request_http_token_authentication if request\.format\.symbol\.in\?\(%i\[ json jsonapi \]\)/, concern)
      assert_equal 1, concern.scan('def verified_request?').size
    end
  end

  test 'a concern this generator does not recognise is left whole and named' do
    concern = File.join(destination_root, 'app/controllers/concerns/authentication.rb')
    edited = File.read(concern).sub("      resume_session\n    end", "      resume_session.present?\n    end")
    File.write(concern, edited)

    # Thor reports a Thor::Error on stderr and stops the run rather than raising it out.
    said = capture(:stderr) { run_generator }

    assert_match(/authentication\.rb is not as rails generate authentication wrote it/, said)
    assert_match(/def authenticated\?/, said)
    assert_equal edited, File.read(concern), 'nothing was rewritten'
    # Nothing at all was written: the check runs before the first copy.
    assert_no_file 'app/models/user/access_token.rb'
    assert_no_file 'app/controllers/user/access_tokens_controller.rb'
    assert_file 'app/models/user.rb' do |user|
      assert_no_match(/access_tokens/, user)
    end
  end

  test 'an app whose concern an earlier run patched gains the header that an OAuth client reads' do
    run_generator
    concern = File.join(destination_root, 'app/controllers/concerns/authentication.rb')
    File.write(concern, File.read(concern).sub(/\n    # An OAuth client learns.*?^    end\n/m, ''))
    assert_no_match(/resource_metadata/, File.read(concern))

    run_generator

    assert_equal File.read(File.expand_path('../dummy/app/controllers/concerns/authentication.rb', __dir__)), File.read(concern)
  end

  test 'an app without the authentication files is told what to run first' do
    File.delete(File.join(destination_root, 'app/models/current.rb'))

    said = capture(:stderr) { run_generator }

    assert_match(%r{app/models/current\.rb is missing.*rails generate authentication.*rails generate fusion_user}, said)
    assert_no_file 'app/models/user/access_token.rb'
  end

  test 'a second run changes nothing' do
    run_generator
    first = %w[
      app/controllers/concerns/authentication.rb app/models/current.rb app/models/user.rb config/routes.rb
    ].index_with { |path| File.read(File.join(destination_root, path)) }

    run_generator ['--force']

    first.each { |path, content| assert_equal content, File.read(File.join(destination_root, path)), path }
    assert_equal 1, Dir.glob(File.join(destination_root, 'db/migrate/*_create_user_access_tokens.rb')).size
    assert_equal 1, Dir.glob(File.join(destination_root, 'db/migrate/*_create_user_oauths.rb')).size
  end

  private

  # What `rails generate authentication` and fusion_user leave for this generator to
  # patch. The concern and Current are read from Rails' own templates (neither has
  # an ERB tag), so the suite notices when a Rails upgrade moves the lines this
  # generator rewrites.
  def write_authentication_scaffold
    stock = Rails::Generators::AuthenticationGenerator.source_root
    write 'app/controllers/concerns/authentication.rb', File.read(File.join(stock, 'app/controllers/concerns/authentication.rb.tt'))
    write 'app/models/current.rb', File.read(File.join(stock, 'app/models/current.rb.tt'))

    write 'app/models/user.rb', <<~RUBY
      class User < ApplicationRecord
        has_secure_password
        has_many :sessions, dependent: :destroy

        normalizes :email_address, with: ->(e) { e.strip.downcase }
      end
    RUBY

    write 'config/routes.rb', <<~RUBY
      Rails.application.routes.draw do
        mount MissionControl::Jobs::Engine, at: "/jobs"

        AutoController.draw_routes(self)
      end
    RUBY
  end

  def write(path, content)
    full = File.join(destination_root, path)
    FileUtils.mkdir_p(File.dirname(full))
    File.write(full, content)
  end
end
