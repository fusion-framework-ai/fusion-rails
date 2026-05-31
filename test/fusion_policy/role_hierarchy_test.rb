# frozen_string_literal: true

require 'test_helper'

class RoleHierarchyTest < ActiveSupport::TestCase
  test 'effective_roles is the transitive closure of inherited roles' do
    assert_equal %i[gold silver bronze], Tier.new(rank: 'gold').effective_roles
    assert_equal %i[silver bronze], Tier.new(rank: 'silver').effective_roles
    assert_equal %i[bronze], Tier.new(rank: 'bronze').effective_roles
  end

  test 'has_role? respects the hierarchy' do
    gold = Tier.new(rank: 'gold')
    assert gold.has_role?(:gold)
    assert gold.has_role?(:silver)
    assert gold.has_role?(:bronze)

    bronze = Tier.new(rank: 'bronze')
    assert bronze.has_role?(:bronze)
    refute bronze.has_role?(:silver)
    refute bronze.has_role?(:gold)
  end

  test 'a hierarchical role atom admits the role and anything that inherits it' do
    vault = Vault.new

    assert vault.visible_to?(Tier.new(rank: 'silver'))  # exact
    assert vault.visible_to?(Tier.new(rank: 'gold'))    # inherits silver
    refute vault.visible_to?(Tier.new(rank: 'bronze'))  # below silver
  end

  test 'effective_roles is empty for models without a declared hierarchy' do
    assert_empty Note.new.effective_roles
    refute Note.new.has_role?(:anything)
  end
end
