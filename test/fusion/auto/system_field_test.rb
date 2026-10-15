# frozen_string_literal: true

require "test_helper"
require "active_support/core_ext/module/delegation"
require_relative "../../../app/models/auto/system_field"

# The id and the timestamps are not the record's own attributes, so the details
# never list them. They sit in the System Information panel instead, as a
# definition list: a UUID truncated to eight characters with a copy button, an
# integer in full, a timestamp in words.
class AutoSystemFieldTest < Minitest::Test
  # Stands in for the view. content_tag is a plain string builder so the test can
  # read the markup back; icon records only that it was asked for.
  class MarkupView
    def content_tag(name, content = nil, options = nil)
      attrs = (options || {}).map { |key, value| %( #{key}="#{value}") }.join
      "<#{name}#{attrs}>#{content}</#{name}>"
    end

    def icon(name, **) = "[icon:#{name}]"
  end

  class Vessel
    def self.column_names = %w[id name created_at updated_at]
    def self.human_attribute_name(name) = name.to_s.humanize

    attr_reader :id, :created_at, :updated_at

    def initialize(id:, created_at: nil, updated_at: nil)
      @id, @created_at, @updated_at = id, created_at, updated_at
    end
  end

  class Ledger
    def self.column_names = %w[id balance]
  end

  def render(record, attribute)
    Auto::SystemField.new(MarkupView.new, record, attribute).render
  end

  def test_only_the_system_columns_the_model_has_are_listed
    assert_equal %i[id created_at updated_at], Auto::SystemField.attributes_for(Vessel)
    assert_equal %i[id], Auto::SystemField.attributes_for(Ledger)
  end

  def test_a_uuid_is_truncated_to_eight_characters_with_a_button_that_copies_the_whole
    html = render(Vessel.new(id: "0195d7a2-4c1e-7b3a-9f10-2a6c8e4d1b57"), :id)

    assert_includes html, "<dt class=\"text-sm text-base-content/60\">ID</dt>"
    assert_includes html, ">0195d7a2...</span>"
    assert_includes html, %(data-clipboard-text-value="0195d7a2-4c1e-7b3a-9f10-2a6c8e4d1b57")
    assert_includes html, %(data-action="clipboard#copy")
    assert_includes html, "[icon:clipboard-document]"
  end

  def test_an_integer_id_is_shown_in_full_without_a_copy_button
    html = render(Vessel.new(id: 42), :id)

    assert_includes html, "<span class=\"font-mono text-sm\">42</span>"
    refute_includes html, "clipboard"
  end

  def test_a_timestamp_reads_as_a_date_and_a_time
    html = render(Vessel.new(id: 1, created_at: Time.new(2026, 9, 16, 14, 5, 0)), :created_at)

    assert_includes html, "<dt class=\"text-sm text-base-content/60\">Created at</dt>"
    assert_includes html, "<span>Sep 16, 2026 at 14:05</span>"
  end

  def test_a_missing_value_is_a_dash
    html = render(Vessel.new(id: 1), :updated_at)

    assert_includes html, "<span class=\"text-base-content/40\">—</span>"
  end
end
