# frozen_string_literal: true

require "dummy_helper"

# A declaration the auto controller cannot honor is refused when the model loads,
# not when a request reaches it.
class AutoDeclarationTest < ActiveSupport::TestCase
  class Ledger < ApplicationRecord; end
  class Entry < ApplicationRecord; end
  class Journal < ApplicationRecord; end
  class Line < ApplicationRecord; end

  setup do
    @root_routes = AutoController.root_routes.map(&:dup)
    @nested_routes = AutoController.nested_routes.transform_values { |routes| routes.map(&:dup) }
  end

  teardown do
    AutoController.root_routes.replace(@root_routes)
    # merge! rather than replace, which would drop the hash's default block too.
    AutoController.nested_routes.clear.merge!(@nested_routes)
    Object.send(:remove_const, :LedgerBooksController) if Object.const_defined?(:LedgerBooksController, false)
    Object.send(:remove_const, :IgnoredNotesController) if Object.const_defined?(:IgnoredNotesController, false)
    Organizations.send(:remove_const, :NotesController) if Organizations.const_defined?(:NotesController, false)
    AutoDeclarationTest.send(:remove_const, :JournalsController) if AutoDeclarationTest.const_defined?(:JournalsController, false)
    AutoDeclarationTest.send(:remove_const, :Journals) if AutoDeclarationTest.const_defined?(:Journals, false)
    Object.send(:remove_const, :Journals) if Object.const_defined?(:Journals, false)
  end

  test "ignore_belongs_to: on a polymorphic association leaves out its type column too" do
    Note.has_auto_controller controller_name: "IgnoredNotesController", sidebar: false, ignore_belongs_to: [ :notable ]

    assert_equal [], IgnoredNotesController.permitted_attributes & [ :notable_id, :notable_type ]
  end

  test "form_replaced? is true where the application has a form partial of its own" do
    Note.has_auto_controller controller_name: "IgnoredNotesController", sidebar: false
    Note.has_auto_controller controller_name: "LedgerBooksController", sidebar: false

    assert_not IgnoredNotesController.form_replaced?(:new), "Fusion's own form is not the application's"
    assert LedgerBooksController.form_replaced?(:new), "test/dummy/app/views/ledger_books/_form.html.erb is the application's"
    assert LedgerBooksController.form_replaced?(:edit)
  end

  test "a nested controller under a polymorphic parent leaves out the type column too" do
    Note.has_nested_auto_controller Organization

    assert_equal [], Organizations::NotesController.permitted_attributes & [ :notable_id, :notable_type ]
  end

  test "has_auto_views checks typeahead_belongs_to: as has_auto_controller does" do
    error = assert_raises(ArgumentError) do
      Class.new(ApplicationController) { include AutoController::AutoViewable; has_auto_views model: Note, sidebar: false, typeahead_belongs_to: [ :nothing ] }
    end
    assert_match(/typeahead_belongs_to: names :nothing, and Note has no belongs_to of that name/, error.message)
  end

  test "an api: style that is not built is refused, naming the ones that are" do
    error = assert_raises(ArgumentError) { Ledger.has_auto_controller api: :xml, sidebar: false }
    assert_match(/api: takes true, :simple or :jsonapi, not :xml/, error.message)
  end

  test "mcp: needs the fusion-mcp gem, which this application does not bundle" do
    error = assert_raises(ArgumentError) { Note.has_auto_controller controller_name: "LedgerBooksController", sidebar: false, mcp: :read_only }

    assert_equal 'Note: mcp: needs the fusion-mcp gem. Add gem "fusion-mcp" to the Gemfile.', error.message
  end

  test "mcp: offers the actions its value names, of those the controller has" do
    with_fusion_mcp do
      { read_only: %i[ index show ], write_only: %i[ create update ], read_write: %i[ index show create update ],
        { only: %i[ show destroy ] } => %i[ show destroy ] }.each do |mcp, actions|
        Note.has_auto_controller controller_name: "LedgerBooksController", sidebar: false, mcp: mcp
        assert_equal actions, LedgerBooksController.mcp_actions, mcp.inspect
        Object.send(:remove_const, :LedgerBooksController)
      end

      Note.has_auto_controller controller_name: "LedgerBooksController", sidebar: false, only: %i[ index show new create ], mcp: :read_write
      assert_equal %i[ index show create ], LedgerBooksController.mcp_actions
    end
  end

  test "a controller declared without mcp: offers nothing" do
    Note.has_auto_controller controller_name: "LedgerBooksController", sidebar: false

    assert_empty LedgerBooksController.mcp_actions
  end

  test "an mcp: value that is not one of the four forms is refused, naming them" do
    with_fusion_mcp do
      [ true, :all, { except: %i[ destroy ] } ].each do |mcp|
        error = assert_raises(ArgumentError) { Note.has_auto_controller controller_name: "LedgerBooksController", sidebar: false, mcp: mcp }
        assert_equal "Note: mcp: takes :read_only, :read_write, :write_only or { only: [ ... ] }, not #{mcp.inspect}", error.message
      end
    end
  end

  test "mcp: refuses a page, an action the controller leaves out, and a value that offers nothing" do
    with_fusion_mcp do
      declare = ->(**options) { Note.has_auto_controller controller_name: "LedgerBooksController", sidebar: false, **options }

      error = assert_raises(ArgumentError) { declare.(mcp: { only: %i[ show new ] }) }
      assert_equal "Note: mcp: offers index, show, create, update, and destroy, not new", error.message

      error = assert_raises(ArgumentError) { declare.(only: %i[ index show ], mcp: { only: %i[ show destroy ] }) }
      assert_equal "Note: mcp: offers destroy, which the controller's only: leaves out", error.message

      error = assert_raises(ArgumentError) { declare.(only: %i[ index show ], mcp: :write_only) }
      assert_equal "Note: mcp: :write_only offers no action, because only: leaves the controller none of them", error.message
    end
  end

  test "typeahead_belongs_to: must name a belongs_to" do
    error = assert_raises(ArgumentError) { Ledger.has_auto_controller sidebar: false, typeahead_belongs_to: [ :owner ] }
    assert_match(/typeahead_belongs_to: names :owner, and AutoDeclarationTest::Ledger has no belongs_to of that name/, error.message)
  end

  test "a nested controller cannot name its own parent in typeahead_belongs_to:" do
    error = assert_raises(ArgumentError) { Note.has_nested_auto_controller Product, typeahead_belongs_to: [ :product ] }
    assert_match(/typeahead_belongs_to: names :product, which is the parent its nested controller is reached through/, error.message)
  end

  test "a child cannot nest under a parent whose only auto controller is renamed" do
    Ledger.has_auto_controller controller_name: "LedgerBooksController", sidebar: false

    error = assert_raises(ArgumentError) { Entry.has_nested_auto_controller Ledger }
    assert_match(/AutoDeclarationTest::LedgersController/, error.message)
    assert_match(/LedgerBooksController/, error.message)
    assert_not AutoController.root_routes.any? { |route| route[:name] == :auto_declaration_test_ledgers }
  end

  test "a nested controller is defined under its parent even when a top-level module shares the namespace's name" do
    Object.const_set(:Journals, Module.new)
    Journal.has_auto_controller sidebar: false
    Line.has_nested_auto_controller Journal

    assert AutoDeclarationTest::Journals.const_defined?(:LinesController, false)
    assert_not ::Journals.const_defined?(:LinesController, false)
  end

  private
    # As when the application bundles fusion-mcp, whose railtie the declaration looks for.
    def with_fusion_mcp
      Object.const_set(:FusionMcp, Module.new).const_set(:Railtie, Class.new)
      yield
    ensure
      Object.send(:remove_const, :FusionMcp)
    end
end
