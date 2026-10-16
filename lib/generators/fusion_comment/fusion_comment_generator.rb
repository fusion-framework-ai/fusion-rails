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

  # A record's Comments tab is a conversation: these replace the auto views for
  # comments where they are reached under a parent, and fall back to them elsewhere.
  def copy_comment_views
    %w[ _comment.html.erb _collection.html.erb _form.html.erb _tab.html.erb edit.html.erb show.html.erb
        create.turbo_stream.erb update.turbo_stream.erb destroy.turbo_stream.erb ].each do |view|
      copy_file "views/comments/#{view}", "app/views/comments/#{view}"
    end
  end

  def copy_comment_tests
    copy_file "test/models/comment_test.rb", "test/models/comment_test.rb"
    copy_file "test/integration/comments_test.rb", "test/integration/comments_test.rb"
  end

  def copy_migration
    migration_template "migration/create_comments.rb.erb", "db/migrate/create_comments.rb"
  end
end
