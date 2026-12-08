# frozen_string_literal: true

require "test_helper"
require "active_support/core_ext/module/delegation"
require "active_support/core_ext/enumerable"
require_relative "../../../app/helpers/fusion_helper"
require_relative "../../../app/helpers/auto_helper"
require_relative "../../../app/models/auto/model_introspection"
require_relative "../../../app/models/auto/table_cell"

# The first column of the index is the row's header cell. A foreign key there names
# the record, as it does in any other column, and a badge there is a badge.
class AutoTableCellTest < Minitest::Test
  class RecordingView
    include FusionHelper
    include AutoHelper

    attr_reader :tags

    def initialize(badged: [])
      @tags = []
      @badged = badged
    end

    def controller
      badged = @badged
      @controller ||= Class.new { define_singleton_method(:render_as_badge) { badged } }.new
    end

    def badge(label, color:) = "badge(#{label})"
    def content_tag(name, content = nil, options = nil)
      @tags << [ name, content, options ]
      content
    end
    def link_to(*) = nil
    def truncate(value, **) = value
    def auto_record_path(*) = nil
    def url_for(*) = nil
  end

  Organization = Struct.new(:name) do
    def self.method_defined?(m) = m == :name
    def self.column_names = %w[ id name ]
  end

  Reflection = Struct.new(:name, :foreign_key, :klass) do
    def polymorphic? = false
  end

  class Approval
    def self.defined_enums = { "decision" => { "approved" => "approved" }, "checked_by" => { "risk_and_compliance_officer" => "risk_and_compliance_officer" } }
    def self.columns_hash = {}
    def self.reflect_on_all_associations(_macro = nil) = [ Reflection.new(:organization, "organization_id", Organization) ]
    def self.human_attribute_name(name) = name.to_s.humanize
    def self.status_color(_) = :success
    def self.name = "Approval"
    def organization_id = "01a0"
    def organization = Organization.new("Apple Corps")
    def decision = "approved"
    def checked_by = "risk_and_compliance_officer"
    def countersigned = true
    def urgent = false
  end

  def test_a_foreign_key_in_the_first_column_names_the_record
    view = RecordingView.new
    Auto::TableCell.new(view, Approval.new, :organization_id, first_column: true).render

    assert_equal [ [ :th, "Apple Corps", { class: "font-medium" } ] ], view.tags
  end

  def test_a_foreign_key_in_another_column_names_the_record_too
    view = RecordingView.new
    Auto::TableCell.new(view, Approval.new, :organization_id).render

    assert_equal [ [ :td, "Apple Corps", { class: nil } ] ], view.tags
  end

  def test_a_badge_in_the_first_column_is_a_badge
    view = RecordingView.new
    Auto::TableCell.new(view, Approval.new, :decision, first_column: true).render

    assert_equal [ [ :th, "badge(Approved)", { class: "font-medium" } ] ], view.tags
  end

  def test_a_badge_leaves_a_minor_word_in_lower_case
    view = RecordingView.new
    Auto::TableCell.new(view, Approval.new, :checked_by).render

    assert_equal [ [ :td, "badge(Risk and Compliance Officer)", { class: nil } ] ], view.tags
  end

  def test_a_boolean_reads_yes_or_no
    view = RecordingView.new
    Auto::TableCell.new(view, Approval.new, :countersigned).render
    Auto::TableCell.new(view, Approval.new, :urgent).render

    assert_equal [ [ :td, "Yes", { class: nil } ], [ :td, "No", { class: nil } ] ], view.tags
  end
end
