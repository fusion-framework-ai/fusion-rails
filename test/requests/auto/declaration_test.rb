# frozen_string_literal: true

require "dummy_helper"

# A declaration the auto controller cannot honor is refused when the model loads,
# not when a request reaches it.
class AutoDeclarationTest < ActiveSupport::TestCase
  class Ledger < ApplicationRecord; end
  class Entry < ApplicationRecord; end

  setup do
    @root_routes = AutoController.root_routes.map(&:dup)
    @nested_routes = AutoController.nested_routes.transform_values { |routes| routes.map(&:dup) }
  end

  teardown do
    AutoController.root_routes.replace(@root_routes)
    # merge! rather than replace, which would drop the hash's default block too.
    AutoController.nested_routes.clear.merge!(@nested_routes)
    Object.send(:remove_const, :LedgerBooksController) if Object.const_defined?(:LedgerBooksController, false)
  end

  test "an api: style that is not built is refused, naming the ones that are" do
    error = assert_raises(ArgumentError) { Ledger.has_auto_controller api: :jsonapi, sidebar: false }
    assert_match(/api: takes true or :simple, not :jsonapi/, error.message)
  end

  test "a child cannot nest under a parent whose only auto controller is renamed" do
    Ledger.has_auto_controller controller_name: "LedgerBooksController", sidebar: false

    error = assert_raises(ArgumentError) { Entry.has_nested_auto_controller Ledger }
    assert_match(/AutoDeclarationTest::LedgersController/, error.message)
    assert_match(/LedgerBooksController/, error.message)
    assert_not AutoController.root_routes.any? { |route| route[:name] == :auto_declaration_test_ledgers }
  end
end
