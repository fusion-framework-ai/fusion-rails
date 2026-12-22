# frozen_string_literal: true

require 'test_helper'
# The generator stamps a migration, so this file needs the constant the rest of the
# suite deliberately runs without.
require 'active_record'
require 'rails/generators'
require 'rails/generators/testing/behavior'
require 'rails/generators/testing/assertions'
require 'generators/fusion_companion_service/fusion_companion_service_generator'

class FusionCompanionServiceGeneratorTest < Rails::Generators::TestCase
  tests FusionCompanionServiceGenerator
  destination File.expand_path('../tmp', __dir__)

  DUMMY = File.expand_path('../dummy', __dir__)
  SETTINGS = File.expand_path('../../lib/generators/fusion_user/templates/config/initializers/fusion_user.rb', __dir__)

  setup do
    prepare_destination
    write_what_fusion_user_leaves
  end

  # test/dummy runs the request suite against these files. Byte equality keeps the two
  # from drifting: change one and this test names the other.
  test 'the models and controllers are what the dummy app runs' do
    run_generator

    %w[
      app/models/companion_service.rb
      app/models/session/access_token.rb
      app/controllers/companion_services/sign_ins_controller.rb
      app/controllers/companion_services/access_tokens_controller.rb
    ].each do |path|
      assert_equal File.read(File.join(DUMMY, path)), File.read(File.join(destination_root, path)), path
    end
    assert_file 'test/integration/companion_service_test.rb'
  end

  test 'a session that is deleted takes its tokens with it' do
    run_generator

    assert_file 'app/models/session.rb', /belongs_to :user\n  has_many :access_tokens, class_name: "Session::AccessToken", dependent: :destroy\n/
    assert_migration 'db/migrate/create_session_access_tokens.rb' do |migration|
      assert_match(/t\.references :session, null: false, foreign_key: \{ on_delete: :cascade \}/, migration)
      assert_match(/add_index :session_access_tokens, :code_digest, unique: true/, migration)
      assert_match(/add_index :session_access_tokens, :token_digest, unique: true/, migration)
    end
  end

  test 'the routes sit above the ones the auto controllers draw' do
    run_generator

    assert_file 'config/routes.rb' do |routes|
      assert_operator routes.index('mount'), :<, routes.index('resources :companion_services')
      assert_operator routes.index('resources :companion_services'), :<, routes.index('AutoController.draw_routes')
    end
  end

  test 'the settings file still parses, and registers no service' do
    run_generator

    assert_file 'config/initializers/fusion_user.rb' do |settings|
      assert RubyVM::InstructionSequence.compile(settings)
      assert_match(/config\.fusion_user\.companion_services = \{\n    # reports: /, settings)
      assert_match(/allowed_sign_up_email_domains = \[\]/, settings)
    end
  end

  test 'an app whose sessions do not expire is told what to run first' do
    write 'app/models/session.rb', "class Session < ApplicationRecord\n  belongs_to :user\nend\n"

    # Thor reports a Thor::Error on stderr and stops the run rather than raising it out.
    said = capture(:stderr) { run_generator }

    assert_match(%r{app/models/session\.rb has no `active` scope.*rails generate fusion_user}, said)
    # Nothing at all was written: the check runs before the first copy.
    assert_no_file 'app/models/companion_service.rb'
    assert_file 'app/models/session.rb' do |session|
      assert_no_match(/access_tokens/, session)
    end
  end

  test 'a second run changes nothing' do
    run_generator
    paths = %w[ app/models/session.rb config/routes.rb config/initializers/fusion_user.rb ]
    first = paths.index_with { |path| File.read(File.join(destination_root, path)) }

    run_generator ['--force']

    first.each { |path, content| assert_equal content, File.read(File.join(destination_root, path)), path }
    assert_equal 1, Dir.glob(File.join(destination_root, 'db/migrate/*_create_session_access_tokens.rb')).size
  end

  private

  def write_what_fusion_user_leaves
    write 'app/models/session.rb', <<~RUBY
      class Session < ApplicationRecord
        belongs_to :user

        # A session nobody has used for this long is over.
        INACTIVITY_LIMIT = 2.weeks

        scope :active, -> { where(updated_at: INACTIVITY_LIMIT.ago..) }
      end
    RUBY
    write 'config/initializers/fusion_user.rb', File.read(SETTINGS)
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
