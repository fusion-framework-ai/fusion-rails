# frozen_string_literal: true

require 'test_helper'

class ForbiddenFieldTest < ActiveSupport::TestCase
  setup do
    @owner   = User.new(name: 'owner')
    @finance = User.new(name: 'finance', roles: [:finance])
  end

  test 'sentinel renders as restricted, serialises to nil, is blank' do
    field = FusionPolicy::ForbiddenField.new

    assert_equal '[restricted]', field.to_s
    assert_nil field.as_json
    assert field.blank?
    refute field.present?
  end

  test 'undeclared and visible fields read normally without a viewer' do
    record = SalaryRecord.new(owner: @owner, amount: 100, notes: 'secret')

    assert_equal 100, record.amount
    assert_equal 'secret', record.notes
  end

  test 'a field the viewer cannot read returns the sentinel' do
    record = SalaryRecord.new(owner: @owner, amount: 100, notes: 'secret').viewed_by(@owner)

    assert_equal 100, record.amount                              # owner may read amount
    assert_kind_of FusionPolicy::ForbiddenField, record.notes    # notes is finance-only
  end

  test 'a permitted viewer reads the real value' do
    record = SalaryRecord.new(owner: @owner, amount: 100, notes: 'secret').viewed_by(@finance)

    assert_equal 'secret', record.notes
  end
end
