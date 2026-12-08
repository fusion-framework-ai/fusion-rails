# frozen_string_literal: true

require "test_helper"
require "active_support/core_ext/module/delegation"
require "active_support/core_ext/enumerable"
require "active_support/core_ext/object/blank"
require_relative "../../../app/helpers/fusion_helper"
require_relative "../../../app/helpers/auto_helper"
require_relative "../../../app/models/auto/model_introspection"
require_relative "../../../app/models/auto/detail_field"

# A record's page reads a boolean as Yes or No. Before, false was blank and showed a
# dash, as if nobody had answered.
class AutoDetailFieldTest < Minitest::Test
  class RecordingView
    include FusionHelper
    include AutoHelper

    def controller
      @controller ||= Class.new { define_singleton_method(:render_as_badge) { [] } }.new
    end

    def content_tag(_name, content = nil, _options = nil) = content.to_s
    def record_or_restricted(value) = value
  end

  class Request
    def self.defined_enums = {}
    def self.columns_hash = {}
    def self.reflect_on_all_associations(_macro = nil) = []
    def self.human_attribute_name(name) = name.to_s.humanize
    def self.name = "Request"

    def urgent = false
    def countersigned = true
  end

  def test_false_reads_no
    assert_equal "UrgentNo", Auto::DetailField.new(RecordingView.new, Request.new, :urgent).render
  end

  def test_true_reads_yes
    assert_equal "CountersignedYes", Auto::DetailField.new(RecordingView.new, Request.new, :countersigned).render
  end
end
