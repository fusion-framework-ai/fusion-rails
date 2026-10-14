# frozen_string_literal: true

require "test_helper"
require "rails/generators"
require "rails/generators/testing/behavior"
require "rails/generators/testing/assertions"
require "generators/fusion_mention/fusion_mention_generator"

class FusionMentionGeneratorTest < Rails::Generators::TestCase
  tests FusionMentionGenerator
  destination File.expand_path("../tmp", __dir__)

  setup { prepare_destination }

  test "copies the token, the helper and the chip" do
    run_generator

    assert_file "app/models/fusion/mention/token.rb", /class Fusion::Mention::Token/
    assert_file "app/helpers/mentions_helper.rb", /def markdown_with_mentions/
    assert_file "app/views/mentions/_chip.html.erb"
  end
end
