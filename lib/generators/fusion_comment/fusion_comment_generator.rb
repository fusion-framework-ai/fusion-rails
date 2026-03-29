# frozen_string_literal: true

require "rails/generators"
require "rails/generators/active_record"

class FusionCommentGenerator < Rails::Generators::Base
  include ActiveRecord::Generators::Migration

  source_root File.expand_path("templates", __dir__)

  def copy_comment_model
    copy_file "models/comment.rb", "app/models/comment.rb"
  end

  def copy_commentable_concern
    copy_file "models/concerns/commentable.rb", "app/models/concerns/commentable.rb"
  end

  def copy_comment_view
    copy_file "views/comments/_comment.html.erb", "app/views/comments/_comment.html.erb"
  end

  def copy_migration
    migration_template "migration/create_comments.rb.erb", "db/migrate/create_comments.rb"
  end
end
