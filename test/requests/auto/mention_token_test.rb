# frozen_string_literal: true

require "dummy_helper"

module Fusion; module Mention; end; end
require File.expand_path("../../../lib/generators/fusion_mention/templates/models/fusion/mention/token.rb", __dir__)

# A mention token names a record by type, id and label. It links to the record only
# when the record has a page: a model whose auto controller offers no show resolves
# to nothing, and its label is printed as text.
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

  test "a label holding square brackets stays inside its token" do
    tag = Tag.create!(name: "Q3 [draft] plan")

    scanned = Fusion::Mention::Token.scan("See #{Fusion::Mention::Token.reference(tag)} today").sole

    assert_equal tag.id.to_s, scanned.id
    assert_equal "Q3 (draft) plan", scanned.label
  end

  test "reference writes a token with the record's name, and scan reads it back" do
    reference = Fusion::Mention::Token.reference(@tag)
    assert_equal "@[Tag:#{@tag.id} Urgent]", reference

    scanned = Fusion::Mention::Token.scan("Filed under #{reference} and @[Tag:#{@tag.id} Second label].")
    assert_equal [ [ "Tag", @tag.id.to_s, "Urgent" ], [ "Tag", @tag.id.to_s, "Second label" ] ],
      scanned.map { |found| [ found.type, found.id, found.label ] }
  end

  test "a token for a model that is not an application record resolves to nothing" do
    assert_nil Fusion::Mention::Token.new(type: "Kernel", id: "1", label: "Kernel").resolve(visible_to: Object.new)
  end

  private
    def token = Fusion::Mention::Token.new(type: "Tag", id: @tag.id, label: "Urgent")
end
