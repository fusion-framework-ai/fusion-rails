# frozen_string_literal: true

require "test_helper"
require "active_support/core_ext/module/delegation"
require "active_support/core_ext/enumerable"
require_relative "../../../app/models/auto/model_introspection"

# A type is choosable at birth and immutable after. The new form of an STI base
# offers its descendants — never the base itself — and everywhere else `type` gets
# the same treatment `id` does: an editable STI type on an existing record would be
# a form field that changes the record's class.
class AutoInheritanceColumnTest < Minitest::Test
  class Faculty
    def self.name = "Faculty"
    def self.sti_name = "Faculty"
    def self.model_name = Struct.new(:human).new("Faculty")
    def self.descendants = []
  end

  class Department
    def self.name = "Department"
    def self.sti_name = "Department"
    def self.model_name = Struct.new(:human).new("Department")
    def self.descendants = []
  end

  class Organization
    def self.inheritance_column = "type"
    def self.column_names = %w[id name parent_id type created_at updated_at]
    def self.columns_hash = {}
    def self.reflect_on_all_associations(_macro = nil) = []
    def self.reflect_on_all_aggregations = []
    def self.name = "Organization"
    def self.descendants = [ Faculty, Department ]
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

  def test_a_base_with_descendants_offers_them_as_type_choices_sorted_and_without_itself
    choices = Auto::ModelIntrospection.for(Organization).type_choices

    assert_equal [ [ "Department", "Department" ], [ "Faculty", "Faculty" ] ], choices
  end

  def test_a_leaf_class_offers_no_type_choice
    assert_empty Auto::ModelIntrospection.for(Department).type_choices
  end
end
