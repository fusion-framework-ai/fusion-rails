# frozen_string_literal: true

require "test_helper"
require "active_support/core_ext/module/delegation"
require "active_support/core_ext/enumerable"
require_relative "../../../app/models/auto/model_introspection"

# An editable STI type is a form field that changes a record's class, so `type` is
# excluded from what the auto-controller permits and shows — the same treatment `id`
# gets, and for the same reason.
class AutoInheritanceColumnTest < Minitest::Test
  class Organization
    def self.inheritance_column = "type"
    def self.column_names = %w[id name parent_id type created_at updated_at]
    def self.columns_hash = {}
    def self.reflect_on_all_associations(_macro = nil) = []
    def self.reflect_on_all_aggregations = []
    def self.name = "Organization"
  end

  def test_the_type_column_is_not_shown_on_the_index
    visible = Auto::ModelIntrospection.for(Organization).visible_columns(%i[name type parent_id])

    assert_equal %i[name parent_id], visible
  end

  # The controller derives the same exclusion; this pins the rule the introspection uses
  # so the two cannot part company.
  def test_a_model_that_renames_its_inheritance_column_is_still_covered
    renamed = Class.new(Organization) do
      def self.inheritance_column = "kind"
      def self.name = "Renamed"
    end

    visible = Auto::ModelIntrospection.for(renamed).visible_columns(%i[name kind type])

    assert_equal %i[name type], visible
  end
end
