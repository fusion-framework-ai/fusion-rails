# frozen_string_literal: true

require 'test_helper'
# The generator stamps migrations, so this file needs the constant the rest of the
# suite deliberately runs without.
require 'active_record'
require 'rails/generators'
require 'rails/generators/testing/behavior'
require 'rails/generators/testing/assertions'
require 'rails/generators/test_unit/authentication/authentication_generator'
require 'rails/generators/rails/authentication/authentication_generator'
require 'generators/fusion_user/fusion_user_generator'

class FusionUserGeneratorTest < Rails::Generators::TestCase
  tests FusionUserGenerator
  destination File.expand_path('../tmp', __dir__)

  setup do
    prepare_destination
    write_authentication_scaffold
  end

  test 'the sign-in failure re-renders the form, and its test expects that' do
    run_generator

    assert_file 'app/controllers/sessions_controller.rb', /render :new, status: :unprocessable_entity/
    assert_file 'test/controllers/sessions_controller_test.rb' do |tests|
      assert_match(/create with invalid credentials" do\n.*\n\n\s*assert_response :unprocessable_entity/, tests)
      assert_equal 1, tests.scan('assert_redirected_to new_session_path').size, 'the sign-out test keeps its redirect'
    end
  end

  test 'the reset test picks a password long enough for the minimum on the model' do
    run_generator

    assert_file 'app/models/user/authenticatable.rb', /validates :password, length: \{ minimum: 12 \}/
    assert_file 'test/controllers/passwords_controller_test.rb' do |tests|
      password = tests[/test "update" do.*?password: "([^"]+)", password_confirmation: "\1"/m, 1]
      assert_operator password.length, :>=, 12
    end
  end

  test 'User includes a concern for each capability, and keeps only its policy' do
    run_generator

    assert_file 'app/models/user.rb', <<~RUBY
      class User < ApplicationRecord
        include Authenticatable, Role, Deactivatable, Contactable

        policy do
          visible_to do
            ruby { |user| user&.has_role?(:member) && !deactivated? }
            sql  { |user| user&.has_role?(:member) ? active : none }
          end
        end
      end
    RUBY
    assert_file 'app/models/user/authenticatable.rb', /has_secure_password\n    has_many :sessions, dependent: :destroy\n    has_many :one_time_passcodes/
    assert_file 'app/models/user/role.rb', /def admin\? = role_admin\?/
    assert_file 'app/models/user/contactable.rb', /def name = /
  end

  test 'each role is a check a policy can name, without invitations, and only once' do
    run_generator
    run_generator ['--force']

    assert_file 'app/models/user/role.rb', /enum :role, .*\n    role_hierarchy admin: %i\[member\], member: %i\[readonly\]\n/
    assert_file 'app/models/user.rb' do |user|
      assert_equal 1, user.scan('include Authenticatable, Role, Deactivatable, Contactable').size
      assert_equal 1, user.scan(/^\s*policy do/).size
    end
  end

  test 'a User from before the concerns keeps its declarations, and gains only what it lacks' do
    write 'app/models/user.rb', <<~RUBY
      class User < ApplicationRecord
        has_many :one_time_passcodes, class_name: "User::OneTimePasscode", dependent: :destroy
        has_secure_password
        enum :role, { admin: "admin", member: "member", readonly: "readonly" }, default: :member, prefix: true
        role_hierarchy admin: %i[member], member: %i[readonly]

        def admin? = role_admin?

        policy do
        end
        validates :password, length: { minimum: 12 }, allow_nil: true
        has_many :sessions, dependent: :destroy

        def deactivate
        end
      end
    RUBY

    run_generator

    assert_file 'app/models/user.rb' do |user|
      assert_match(/class User < ApplicationRecord\n  include Contactable\n/, user)
      assert_equal 1, user.scan('has_secure_password').size
    end
    %w[ authenticatable role deactivatable ].each { |concern| assert_no_file "app/models/user/#{concern}.rb" }
  end

  test 'every email goes from the address in the environment, with the logo attached, once' do
    run_generator
    run_generator ['--force']

    assert_file 'app/mailers/application_mailer.rb', <<~RUBY
      class ApplicationMailer < ActionMailer::Base
        default from: ENV["MAILER_FROM_ADDRESS"]
        layout "mailer"

        before_action :attach_logo

        private

          # Email carries no stylesheet, so it cannot color the inline mark every page
          # renders. It attaches the raster drawn from that same partial instead.
          def attach_logo
            attachments.inline["logo.png"] = File.read(FusionRails.logo_raster)
          end
      end
    RUBY
  end

  test 'each sign-in page grows to fit its form, with a margin above and a gutter at the sides' do
    run_generator

    %w[ sessions/new users/new passwords/new passwords/edit user/one_time_passcodes/edit ].each do |page|
      assert_file "app/views/#{page}.html.erb" do |view|
        classes = view[/\A<div class="([^"]+)">/, 1].split
        assert_includes classes, 'min-h-screen', page
        assert_not_includes classes, 'h-screen', page
        assert_includes classes, 'px-4', page
        assert (classes & %w[ pt-12 py-12 ]).any?, "#{page} has no margin above its form"
      end
    end
  end

  test 'a session unused for two weeks no longer signs in, and a second run changes nothing' do
    run_generator
    run_generator ['--force']

    assert_file 'app/models/session.rb' do |model|
      assert_equal 1, model.scan('INACTIVITY_LIMIT = 2.weeks').size
    end
    assert_file 'app/controllers/concerns/authentication.rb',
      /Session\.active\.find_by\(id: cookies\.signed\[:session_id\]\)&\.resume if/
  end

  test 'a deactivated user cannot sign in, and a second run changes nothing' do
    run_generator
    run_generator ['--force']

    assert_file 'app/models/user/deactivatable.rb' do |concern|
      assert_equal 1, concern.scan(/def deactivate$/).size
    end
    assert_file 'app/controllers/sessions_controller.rb', /User\.active\.authenticate_by\(/
    assert_file 'config/routes.rb' do |routes|
      assert_equal 1, routes.scan('resources :users, only: %i[ index show destroy ]').size
      assert_equal 1, routes.scan('resources :sign_ups').size
    end
    assert_file 'app/controllers/admin/users_controller.rb', /has_auto_views model: User/
    assert_file 'config/initializers/fusion_user.rb', /enable_direct_sign_up = true/
    assert_file 'app/models/user/sign_up.rb'
    assert_file 'app/controllers/user/google_sign_ins_controller.rb'
    assert_migration 'db/migrate/add_deactivated_at_to_users.rb'
  end

  test 'a second run leaves the sign-out test alone' do
    run_generator
    run_generator ['--force']

    assert_file 'test/controllers/sessions_controller_test.rb' do |tests|
      assert_equal 1, tests.scan('assert_response :unprocessable_entity').size
      assert_equal 1, tests.scan('assert_redirected_to new_session_path').size
    end
  end

  private

  # What `rails generate authentication` leaves for this generator to patch. The two
  # tests are read from Rails' own templates, so the suite notices when a Rails
  # upgrade moves the lines this generator rewrites.
  def write_authentication_scaffold
    write 'app/models/user.rb', <<~RUBY
      class User < ApplicationRecord
        has_secure_password
        has_many :sessions, dependent: :destroy

        normalizes :email_address, with: ->(e) { e.strip.downcase }
      end
    RUBY

    write 'app/mailers/application_mailer.rb', <<~RUBY
      class ApplicationMailer < ActionMailer::Base
        default from: "from@example.com"
        layout "mailer"
      end
    RUBY

    write 'app/controllers/sessions_controller.rb', <<~RUBY
      class SessionsController < ApplicationController
        allow_unauthenticated_access only: %i[ new create ]

        def new
        end

        def create
          if user = User.authenticate_by(params.permit(:email_address, :password))
            start_new_session_for user
            redirect_to after_authentication_url
          else
            redirect_to new_session_path, alert: "Try another email address or password."
          end
        end
      end
    RUBY

    write 'app/controllers/passwords_controller.rb', "class PasswordsController < ApplicationController\nend\n"
    write 'config/routes.rb', "Rails.application.routes.draw do\nend\n"

    stock = TestUnit::Generators::AuthenticationGenerator.source_root
    app = Rails::Generators::AuthenticationGenerator.source_root
    write 'app/models/session.rb', File.read(File.join(app, 'app/models/session.rb.tt'))
    write 'app/controllers/concerns/authentication.rb', File.read(File.join(app, 'app/controllers/concerns/authentication.rb.tt'))
    write 'test/controllers/sessions_controller_test.rb', File.read(File.join(stock, 'test/controllers/sessions_controller_test.rb'))
    write 'test/controllers/passwords_controller_test.rb', File.read(File.join(stock, 'test/controllers/passwords_controller_test.rb.tt'))
  end

  def write(path, content)
    path = File.join(destination_root, path)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, content)
  end
end
