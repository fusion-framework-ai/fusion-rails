# frozen_string_literal: true

require 'test_helper'

class RegistryTest < ActiveSupport::TestCase
  test 'new and create resolve to creatable_by' do
    assert_equal :creatable_by, FusionPolicy.verb_for(:new)
    assert_equal :creatable_by, FusionPolicy.verb_for(:create)
    assert_equal :creatable_by, FusionPolicy.verb_for(:creatable)
  end
end
