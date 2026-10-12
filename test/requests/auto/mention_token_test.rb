# frozen_string_literal: true

require "dummy_helper"

module Fusion; module Mention; end; end
require File.expand_path("../../../lib/generators/fusion_mention/templates/models/fusion/mention/token.rb", __dir__)

# A mention links to a record only when the record has a page: a model whose auto
# controller offers no show resolves to nothing, and its label is printed as text.
class MentionTokenTest < ActiveSupport::TestCase
  setup do
    @tag = Tag.create!(name: "Urgent")
    @controller = AutoController.controller_for_model(Tag)
    @auto_actions = @controller.auto_actions
  end

  teardown { @controller.auto_actions = @auto_actions }

  test "a record whose auto controller offers show resolves" do
    assert_equal @tag, token.resolve(visible_to: Object.new)
  end

  test "a record whose auto controller offers no show does not resolve" do
    @controller.auto_actions = %i[new create]

    assert_nil token.resolve(visible_to: Object.new)
  end

  private
    def token = Fusion::Mention::Token.new(type: "Tag", id: @tag.id, label: "Urgent")
end
