# frozen_string_literal: true

require 'test_helper'
# The generator stamps a migration, so this file needs the constant the rest of the
# suite deliberately runs without.
require 'active_record'
require 'rails/generators'
require 'rails/generators/testing/behavior'
require 'rails/generators/testing/assertions'
require 'generators/fusion_comment/fusion_comment_generator'

class FusionCommentGeneratorTest < Rails::Generators::TestCase
  tests FusionCommentGenerator
  destination File.expand_path('../tmp', __dir__)

  setup do
    prepare_destination
    write 'app/models/user.rb', <<~RUBY
      class User < ApplicationRecord
        has_secure_password
      end
    RUBY
  end

  test 'the user gets the comments the comment auto controller reads through' do
    run_generator

    assert_file 'app/models/comment.rb', /has_auto_controller scope: -> \{ Current\.user \}, only: %i\[ index show \]/
    assert_file 'app/models/user.rb', /class User < ApplicationRecord\n  has_many :comments, dependent: :nullify\n/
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
    %w[ _comment _collection _form _tab edit show ].each { |view| assert_file "app/views/comments/#{view}.html.erb" }
    %w[ create update destroy ].each { |action| assert_file "app/views/comments/#{action}.turbo_stream.erb" }
    assert_migration 'db/migrate/create_comments.rb', /create_table :comments/
  end

  test 'copies the comment tests' do
    run_generator

    assert_file 'test/models/comment_test.rb'
    assert_file 'test/integration/comments_test.rb'
  end

  private

  def write(path, content)
    full = File.join(destination_root, path)
    FileUtils.mkdir_p(File.dirname(full))
    File.write(full, content)
  end
end
