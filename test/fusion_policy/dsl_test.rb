# frozen_string_literal: true

require 'test_helper'

class DslTest < ActiveSupport::TestCase
  def collect(&)
    dsl = FusionPolicy::DSL.new
    dsl.instance_eval(&)
    dsl
  end

  test 'records symbol lists for known and custom verbs' do
    dsl = collect do
      visible_to     :owner, :finance
      publishable_by :manager
    end

    assert_equal %i[owner finance], dsl.rules[:visible_to].atoms
    assert_equal %i[manager], dsl.rules[:publishable_by].atoms
    refute dsl.rules[:visible_to].escape_hatch?
  end

  test 'everything declares the four standard verbs, and a verb after it replaces its share' do
    dsl = collect do
      everything     :member
      destroyable_by :admin
    end

    assert_equal %i[visible_to creatable_by editable_by destroyable_by], dsl.rules.keys
    assert_equal %i[member], dsl.rules[:editable_by].atoms
    assert_equal %i[admin], dsl.rules[:destroyable_by].atoms
  end

  test 'records the ruby/sql/reason escape hatch' do
    dsl = collect do
      exportable_by do
        ruby { |user| user }
        sql  { |user| user }
        reason 'nope'
      end
    end

    rule = dsl.rules[:exportable_by]
    assert rule.escape_hatch?
    assert_equal 'nope', rule.reason_text
    assert_respond_to rule.ruby, :call
    assert_respond_to rule.sql, :call
  end

  test 'records field-level rules' do
    dsl = collect do
      visible_to :owner
      field(:amount) { visible_to :finance }
    end

    assert_equal %i[finance], dsl.field_rules[:amount].atoms
    assert_equal :visible_to, dsl.field_rules[:amount].verb
  end
end
