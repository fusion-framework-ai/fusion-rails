# frozen_string_literal: true

require 'test_helper'
# The generator stamps a migration, so this file needs the constant the rest of the
# suite deliberately runs without.
require 'active_record'
require 'rails/generators'
require 'rails/generators/testing/behavior'
require 'rails/generators/testing/assertions'
require 'generators/fusion_comment/fusion_comment_generator'

# The commands the generator runs (bundle, yarn, the Active Storage and Action Text
# installers) are recorded rather than run; what it writes is checked as written.
class FusionCommentGeneratorTest < Rails::Generators::TestCase
  class RecordingGenerator < FusionCommentGenerator
    source_root FusionCommentGenerator.source_root

    def self.recorded = (@recorded ||= [])

    no_commands do
      def run(command, config = {}) = self.class.recorded << command
      def rails_command(command, options = {}) = self.class.recorded << "bin/rails #{command}"
    end
  end

  tests RecordingGenerator
  destination File.expand_path('../tmp', __dir__)

  setup do
    prepare_destination
    RecordingGenerator.recorded.clear
    write 'app/models/user.rb', <<~RUBY
      class User < ApplicationRecord
        has_secure_password
      end
    RUBY
    write 'Gemfile', %(gem "rails"\n# gem "image_processing", "~> 1.2"\n)
    write 'config/routes.rb', "Rails.application.routes.draw do\nend\n"
    write 'config/importmap.rb', %(pin "application"\n)
    write 'app/javascript/application.js', %(import "controllers"\n)
    write 'app/views/layouts/auto.html.erb', %(<head>\n    <%= stylesheet_link_tag :app, "data-turbo-track": "reload" %>\n</head>\n)
    write 'app/views/layouts/_navbar.html.erb', %(<div class="navbar-end">\n    <%= render "layouts/theme_picker" %>\n</div>\n)
  end

  test 'adds Lexxy and image_processing, and the tables rich text and files are kept in' do
    run_generator

    assert_file 'Gemfile', /^gem "lexxy", "~> 1.0"$/, /^gem "image_processing", "~> 1.2"$/
    assert_equal [ 'bundle install --quiet', 'bin/rails active_storage:install', 'bin/rails action_text:install:migrations',
      'bin/rails generate fusion_mention' ], RecordingGenerator.recorded
  end

  test 'leaves the tables of an application that already has them' do
    write 'db/migrate/20260101000000_create_active_storage_tables.active_storage.rb', "# present\n"
    write 'db/schema.rb', %(create_table "action_text_rich_texts"\n)
    run_generator

    assert_equal [ 'bundle install --quiet', 'bin/rails generate fusion_mention' ], RecordingGenerator.recorded
  end

  test 'leaves the record chips of an application that already has them' do
    write 'app/helpers/mentions_helper.rb', "module MentionsHelper\nend\n"
    run_generator

    assert_not_includes RecordingGenerator.recorded, 'bin/rails generate fusion_mention'
  end

  test 'an import map application pins Lexxy and imports it' do
    run_generator

    assert_file 'config/importmap.rb', /^pin "lexxy", to: "lexxy.min.js"$/, /^pin "@rails\/activestorage", to: "activestorage.esm.js"$/
    assert_file 'app/javascript/application.js', /^import "lexxy"$/
  end

  test 'an application that bundles its JavaScript takes Lexxy from its package' do
    write 'Gemfile', %(gem "rails"\ngem "jsbundling-rails"\n)
    run_generator

    assert_includes RecordingGenerator.recorded, 'yarn add @37signals/lexxy @rails/activestorage'
    assert_file 'app/javascript/application.js', /^import "@37signals\/lexxy"$/
    assert_file 'config/importmap.rb', %(pin "application"\n)
  end

  test "links Lexxy's stylesheet ahead of the application's, which holds the theme" do
    run_generator

    assert_file 'app/views/layouts/auto.html.erb',
      /stylesheet_link_tag "lexxy", "data-turbo-track": "reload" %>\n    <%= stylesheet_link_tag :app/
    assert_file 'app/assets/stylesheets/lexxy_theme.css', /--lexxy-color-ink: var\(--color-base-content\)/
    assert_file 'app/views/layouts/action_text/contents/_content.html.erb', /lexxy-content/
  end

  test 'keeps a file partial the application has made its own' do
    write 'app/views/active_storage/blobs/_blob.html.erb', "<%# the app's own %>\n"
    run_generator [ '--force' ]

    assert_file 'app/views/active_storage/blobs/_blob.html.erb', "<%# the app's own %>\n"
  end

  test 'makes users mentionable, with the routes, controllers, mailer and bell a mention needs' do
    run_generator

    assert_file 'app/models/user.rb', /include Mentionable/
    assert_file 'app/models/user/mentionable.rb', /application\/vnd\.actiontext\.mention/
    assert_file 'app/models/mention.rb'
    assert_file 'app/models/mention/readable.rb'
    assert_file 'app/models/comment/mentions.rb'
    assert_file 'config/routes.rb', /resource :reading, only: :create, module: :mentions/, /resource :bulk_reading, only: :create/
    %w[ users readings bulk_readings ].each { |name| assert_file "app/controllers/mentions/#{name}_controller.rb" }
    assert_file 'app/mailers/mention_mailer.rb'
    assert_file 'app/helpers/comments_helper.rb'
    %w[ _bell _unread _mention _summary users/index ].each { |view| assert_file "app/views/mentions/#{view}.html.erb" }
    assert_file 'app/views/layouts/_navbar.html.erb',
      /<%= render "mentions\/bell" if authenticated\? %>\n    <%= render "layouts\/theme_picker" %>/
    assert_migration 'db/migrate/create_mentions.rb', /create_table :mentions/
  end

  test 'an application with comments from before gets the migration that moves their bodies' do
    write 'db/migrate/20250101000000_create_comments.rb', "# an earlier version, already run\n"
    run_generator [ '--force' ]

    assert_file 'db/migrate/20250101000000_create_comments.rb', "# an earlier version, already run\n"
    assert_migration 'db/migrate/move_comment_bodies_to_rich_text.rb', /rename_column :comments, :body, :plain_text_body/
  end

  test 'a second run adds nothing twice' do
    run_generator
    run_generator [ '--force' ]

    assert_file('Gemfile') { |gemfile| assert_equal 1, gemfile.scan('gem "lexxy"').size }
    assert_file('config/importmap.rb') { |importmap| assert_equal 1, importmap.scan('pin "lexxy"').size }
    assert_file('app/javascript/application.js') { |js| assert_equal 1, js.scan('import "lexxy"').size }
    assert_file('app/views/layouts/auto.html.erb') { |layout| assert_equal 1, layout.scan('stylesheet_link_tag "lexxy"').size }
    assert_file('app/views/layouts/_navbar.html.erb') { |navbar| assert_equal 1, navbar.scan('mentions/bell').size }
    assert_file('config/routes.rb') { |routes| assert_equal 1, routes.scan('namespace :mentions').size }
    assert_file('app/models/user.rb') { |user| assert_equal 1, user.scan('Mentionable').size }
  end

  test 'the user gets the comments the comment auto controller reads through' do
    run_generator

    assert_file 'app/models/comment.rb', /has_auto_controller scope: -> \{ Current\.user \}, only: %i\[ index show \]/
    assert_file 'app/models/user.rb', /class User < ApplicationRecord\n  include Mentionable\n\n  has_many :comments, dependent: :nullify\n/
  end

  test 'a second run adds the association once' do
    run_generator
    run_generator

    assert_file 'app/models/user.rb' do |user|
      assert_equal 1, user.scan('has_many :comments').size
    end
  end

  test 'copies the comment model, its concern, its conversation views and a migration' do
    run_generator

    assert_file 'app/models/comment.rb', /editable_by :owner\n    destroyable_by :owner, :admin/
    assert_file 'app/models/concerns/commentable.rb', /order\(:created_at\)/
    %w[ _comment _collection _form _mention_prompt _tab edit show ].each { |view| assert_file "app/views/comments/#{view}.html.erb" }
    %w[ create update destroy ].each { |action| assert_file "app/views/comments/#{action}.turbo_stream.erb" }
    assert_migration 'db/migrate/create_comments.rb', /t\.text :plain_text_body/
  end

  test 'copies the comment tests' do
    run_generator

    %w[ models/comment_test models/mention_test integration/comments_test integration/mentions_test
        mailers/mention_mailer_test ].each { |test| assert_file "test/#{test}.rb" }
  end

  private

  def write(path, content)
    full = File.join(destination_root, path)
    FileUtils.mkdir_p(File.dirname(full))
    File.write(full, content)
  end
end
