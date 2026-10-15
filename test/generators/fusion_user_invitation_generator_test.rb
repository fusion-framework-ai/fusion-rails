# frozen_string_literal: true

require 'test_helper'
# The generator stamps a migration, so this file needs the constant the rest of the
# suite deliberately runs without.
require 'active_record'
require 'rails/generators'
require 'rails/generators/testing/behavior'
require 'rails/generators/testing/assertions'
require 'generators/fusion_user_invitation/fusion_user_invitation_generator'

class FusionUserInvitationGeneratorTest < Rails::Generators::TestCase
  tests FusionUserInvitationGenerator
  destination File.expand_path('../tmp', __dir__)

  setup do
    prepare_destination
    FileUtils.mkdir_p(File.join(destination_root, 'app/models'))
    FileUtils.mkdir_p(File.join(destination_root, 'config'))
    write_user_model
  end

  test 'copies the invitation and its acceptance surface' do
    write_routes

    run_generator

    assert_file 'app/models/user/invitation.rb', /has_secure_token :token/
    assert_file 'app/mailers/user/invitation_mailer.rb'
    assert_file 'app/views/user/invitation_mailer/invite.html.erb'
    assert_file 'app/controllers/user_invitations/acceptances_controller.rb'
    assert_file 'app/views/user_invitations/acceptances/show.html.erb'
    assert_migration 'db/migrate/create_user_invitations.rb'
  end

  test 'the acceptance page has a margin above its form and a gutter at the sides' do
    write_routes

    run_generator

    assert_file 'app/views/user_invitations/acceptances/show.html.erb' do |view|
      classes = view[/\A<div class="([^"]+)">/, 1].split
      assert_includes classes, 'pt-12'
      assert_includes classes, 'px-4'
    end
  end

  test 'draws the acceptance route beside the auto-controller, below mounted engines' do
    write_routes

    run_generator

    routes = File.read(File.join(destination_root, 'config/routes.rb'))
    assert_operator routes.index('mount SomeEngine'), :<, routes.index('resources :user_invitations'),
                    'engine mounts must stay above the injected routes'
    assert_operator routes.index('resources :user_invitations'), :<, routes.index('AutoController.draw_routes')
    assert_match(/^  resources :user_invitations/, routes)
  end

  test 'falls back to the top of a routes file with no auto-controller' do
    write_routes(auto_controller: false)

    run_generator

    assert_file 'config/routes.rb', /draw do\n  resources :user_invitations/
  end

  test 'injects the invitations association, so a deleted user does not hit the foreign key' do
    write_routes

    run_generator
    run_generator ['--force']

    assert_file 'app/models/user.rb', /has_one :invitation, class_name: "User::Invitation", dependent: :nullify/
    assert_equal 1, File.read(File.join(destination_root, 'app/models/user.rb')).scan('has_one :invitation').size
  end

  test 'injects build_from_invitation, which an app widens' do
    write_routes

    run_generator

    assert_file 'app/models/user.rb', /def self\.build_from_invitation\(invitation, password:\)/
  end

  test 'leaves a build_from_invitation the app has widened alone' do
    write_routes
    run_generator

    user_model = File.join(destination_root, 'app/models/user.rb')
    File.write(user_model, File.read(user_model).sub(/def self\.build_from_invitation.*?\n  end\n/m,
      "def self.build_from_invitation(invitation, password:)\n    :widened\n  end\n"))

    run_generator ['--force']

    assert_equal 1, File.read(user_model).scan('build_from_invitation').size
    assert_file 'app/models/user.rb', /:widened/
  end

  test 'injects role_hierarchy so :admin resolves in the policy' do
    write_routes

    run_generator

    assert_file 'app/models/user.rb', /role_hierarchy admin: %i\[member\]/
  end

  test 'adds the user column instead of the table when the table is already migrated, and only once' do
    write_routes
    FileUtils.mkdir_p(File.join(destination_root, 'db/migrate'))
    FileUtils.touch(File.join(destination_root, 'db/migrate/20260101000000_create_user_invitations.rb'))

    run_generator
    run_generator ['--force']

    %w[add_user_to_user_invitations unique_user_on_user_invitations].each do |name|
      found = Dir.glob(File.join(destination_root, "db/migrate/*_#{name}.rb"))
      assert_equal 1, found.size, "#{name} was not issued exactly once across two runs"
    end
    assert_empty Dir.glob(File.join(destination_root, 'db/migrate/*_create_user_invitations.rb')) -
                 [ File.join(destination_root, 'db/migrate/20260101000000_create_user_invitations.rb') ]
  end

  test 'is idempotent' do
    write_routes

    run_generator
    run_generator

    routes = File.read(File.join(destination_root, 'config/routes.rb'))
    assert_equal 1, routes.scan('resources :user_invitations').size

    user = File.read(File.join(destination_root, 'app/models/user.rb'))
    assert_equal 1, user.scan('role_hierarchy').size
  end

  test 'leaves an edited invitation email alone unless forced' do
    write_routes
    run_generator

    email = File.join(destination_root, 'app/views/user/invitation_mailer/invite.html.erb')
    File.write(email, '<p>Our own wording.</p>')

    run_generator ['--force']
    assert_equal '<p>Our own wording.</p>', File.read(email)

    run_generator ['--force', '--force-email']
    assert_match(/@invitation.first_name/, File.read(email))
  end

  private

  def write_user_model
    File.write(File.join(destination_root, 'app/models/user.rb'), <<~RUBY)
      class User < ApplicationRecord
        has_secure_password
        enum :role, { admin: "admin", member: "member", readonly: "readonly" }, default: :member, prefix: true
      end
    RUBY
  end

  def write_routes(auto_controller: true)
    File.write(File.join(destination_root, 'config/routes.rb'), <<~RUBY)
      Rails.application.routes.draw do
        mount SomeEngine, at: "/jobs"
      #{'  AutoController.draw_routes(self)' if auto_controller}
        root "dashboard#show"
      end
    RUBY
  end
end
