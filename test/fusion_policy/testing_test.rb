# frozen_string_literal: true

require 'test_helper'

class TestingHelperTest < ActiveSupport::TestCase
  include FusionPolicy::Testing

  FakeRelation = Struct.new(:ids) do
    def pluck(_column) = ids
  end

  Record = Struct.new(:id, :visible) do
    def visible_to?(_user) = visible
    def editable_by?(_user) = visible
  end

  def model_with_scope(ids)
    model = Class.new
    model.define_singleton_method(:for_user) { |_user| FakeRelation.new(ids) }
    model
  end

  test 'passes when the scope and the ruby predicate agree' do
    records = [Record.new(1, true), Record.new(2, false), Record.new(3, true)]

    assert_policy_consistent model_with_scope([1, 3]), :visible_to,
                             users: [User.new], records: records
  end

  test 'fails when the scope and the ruby predicate disagree' do
    records = [Record.new(1, true), Record.new(2, false), Record.new(3, true)]

    assert_raises(Minitest::Assertion) do
      assert_policy_consistent model_with_scope([1]), :visible_to,
                               users: [User.new], records: records
    end
  end

  test 'refuses a verb that has no scope to compare' do
    records = [Record.new(1, true), Record.new(2, false)]

    error = assert_raises(ArgumentError) do
      assert_policy_consistent model_with_scope([1]), :editable_by,
                               users: [User.new], records: records
    end
    assert_match 'editable_by has no scope', error.message
  end
end
