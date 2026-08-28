# frozen_string_literal: true

require "test_helper"
require_relative "../../../app/models/auto/model_introspection"

# A nested controller reaches its records through whatever the parent declared, and
# both numbers nest. A review holding one case is the same nesting as a student
# holding many reviews; only the way the child is reached differs, because a parent
# holding one has no collection to ask.
class AutoNestedReflectionTest < Minitest::Test
  Association = Struct.new(:macro, :name, :foreign_key, :type, :target, keyword_init: true) do
    def collection? = macro == :has_many
    def klass = target
  end

  # A polymorphic belongs_to cannot answer for its class, so being asked is the failure.
  Polymorphic = Struct.new(:macro, :name) do
    def collection? = false
    def klass = raise("a polymorphic belongs_to has no class")
  end

  class Case; end
  class Deferral; end
  class Closure; end

  class Review
    def self.reflect_on_all_associations
      [
        Polymorphic.new(macro: :belongs_to, name: :engagement_attemptable),
        Association.new(macro: :has_many, name: :deferrals, foreign_key: "review_id", target: Deferral),
        Association.new(macro: :has_one, name: :case, foreign_key: "review_id", target: Case),
        Association.new(macro: :has_one, name: :closure, foreign_key: "closeable_id",
                        type: "closeable_type", target: Closure)
      ]
    end
  end

  class Student
    def self.reflect_on_all_associations = []
  end

  def test_a_parent_holding_many_answers_with_its_collection
    reflection = Auto::ModelIntrospection.nested_reflection_on(Review, holding: Deferral)

    assert_equal :deferrals, reflection.name
    assert reflection.collection?
  end

  def test_a_parent_holding_one_answers_with_the_column_the_child_is_found_by
    reflection = Auto::ModelIntrospection.nested_reflection_on(Review, holding: Case)

    assert_equal :case, reflection.name
    refute reflection.collection?
    assert_equal "review_id", reflection.foreign_key
  end

  # The old lookup asked only for collections, so a has_one parent answered nil and
  # the controller sent nil down to public_send.
  def test_only_a_collection_answers_the_collection_lookup
    assert_nil Auto::ModelIntrospection.collection_name_on(Review, holding: Case)
    assert_equal :deferrals, Auto::ModelIntrospection.collection_name_on(Review, holding: Deferral)
  end

  # A polymorphic child shares its foreign key with every other type, so the type
  # column is half of finding it.
  def test_a_polymorphic_holding_answers_with_its_type_column_too
    reflection = Auto::ModelIntrospection.nested_reflection_on(Review, holding: Closure)

    assert_equal "closeable_id", reflection.foreign_key
    assert_equal "closeable_type", reflection.type
  end

  def test_a_parent_declaring_nothing_answers_nil
    assert_nil Auto::ModelIntrospection.nested_reflection_on(Student, holding: Case)
  end
end
