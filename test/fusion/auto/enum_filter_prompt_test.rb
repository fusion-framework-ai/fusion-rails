# frozen_string_literal: true

require "test_helper"
require "active_support/core_ext/string/inflections"
require_relative "../../../app/helpers/fusion_helper"
require_relative "../../../app/helpers/auto_helper"

# The first option of an enum's filter above an index. A name that ends in a
# preposition has no plural: "checked_by" read "All Checked bies".
class AutoEnumFilterPromptTest < Minitest::Test
  include AutoHelper

  def test_a_noun_is_made_plural
    assert_equal "All Statuses", enum_filter_prompt("status")
  end

  def test_a_name_that_ends_in_a_preposition_reads_anyone
    assert_equal "Checked by anyone", enum_filter_prompt("checked_by")
    assert_equal "Assigned to anyone", enum_filter_prompt("assigned_to")
  end
end
