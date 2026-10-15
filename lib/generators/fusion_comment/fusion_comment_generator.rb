# frozen_string_literal: true

require "rails/generators"
require "rails/generators/active_record"
require "generators/fusion_rails/kept_migrations"

class FusionCommentGenerator < Rails::Generators::Base
  include ActiveRecord::Generators::Migration
  include FusionRails::KeptMigrations

  source_root File.expand_path("templates", __dir__)

  def copy_comment_model
    copy_file "models/comment.rb", "app/models/comment.rb"
  end

  def copy_commentable_concern
    copy_file "models/concerns/commentable.rb", "app/models/concerns/commentable.rb"
  end

  # The comment auto controller reaches its records through the signed-in user.
  def inject_comments_association_into_user
    user_model = File.join(destination_root, "app/models/user.rb")
    return if File.read(user_model).include?("has_many :comments")

    inject_into_file "app/models/user.rb", after: "class User < ApplicationRecord\n" do
      "  has_many :comments, dependent: :nullify\n"
    end
  end

  def copy_comment_view
    copy_file "views/comments/_comment.html.erb", "app/views/comments/_comment.html.erb"
  end

  def copy_comment_tests
    copy_file "test/models/comment_test.rb", "test/models/comment_test.rb"
    copy_file "test/integration/comments_test.rb", "test/integration/comments_test.rb"
  end

  def copy_migration
    migration_template "migration/create_comments.rb.erb", "db/migrate/create_comments.rb"
  end
end
