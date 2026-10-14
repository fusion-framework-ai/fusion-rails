# frozen_string_literal: true

require "test_helper"
# The generator stamps a migration, so this file needs the constant the rest of the
# suite deliberately runs without.
require "active_record"
require "rails/generators"
require "rails/generators/testing/behavior"
require "rails/generators/testing/assertions"
require "generators/fusion_comment/fusion_comment_generator"

class FusionCommentGeneratorTest < Rails::Generators::TestCase
  tests FusionCommentGenerator
  destination File.expand_path("../tmp", __dir__)

  setup { prepare_destination }

  test "copies the open comment model, its concern, its partial and a migration" do
    run_generator

    assert_file "app/models/comment.rb", /policy everything: :anyone/
    assert_file "app/models/concerns/commentable.rb"
    assert_file "app/views/comments/_comment.html.erb"
    assert_migration "db/migrate/create_comments.rb", /create_table :comments/
  end
end
