# frozen_string_literal: true

require 'test_helper'

class ResultTest < ActiveSupport::TestCase
  def deny(record, action, rule)
    FusionPolicy::Result.new(
      authorized: false, record: record, action: action,
      verb: FusionPolicy.verb_for(action), rule: rule
    )
  end

  def rule(*atoms)
    r = FusionPolicy::Rule.new(:visible_to)
    r.atoms = atoms
    r
  end

  test 'single-atom rule resolves the per-check key' do
    result = deny(Post.new, :show, rule(:finance))

    assert_equal 'Only the finance team can access this.', result.reason
  end

  test 'multi-atom rule skips the per-check key and falls to default' do
    result = deny(Post.new, :show, rule(:finance, :owner))

    assert_equal FusionPolicy::DEFAULT_DENIAL, result.reason
  end

  test 'model+action key wins over everything more general' do
    result = deny(SalaryRecord.new, :destroy, rule(:admin))

    assert_equal 'Only an administrator can delete salary records.', result.reason
  end

  test 'escape-hatch inline reason wins' do
    hatch = FusionPolicy::Rule.new(:exportable_by)
    hatch.ruby = ->(user) { user }
    hatch.reason_text = 'You need an active subscription to export.'

    assert_equal 'You need an active subscription to export.',
                 deny(Post.new, :exportable, hatch).reason
  end

  test 'unknown everything falls to the shipped default' do
    assert_equal FusionPolicy::DEFAULT_DENIAL, deny(Note.new, :show, rule(:owner)).reason
  end
end
