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

    attr_reader :links

    def content_tag(_name, content = nil, _options = nil) = content.to_s
    def link_to(text, url, **options)
      (@links ||= []) << [ text, url, options ]
      text
    end
    def url_for(attached) = "/files/#{attached.filename}"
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

  Attached = Struct.new(:filename) do
    def attached? = true
  end

  AttachmentReflection = Struct.new(:macro)

  class Contract
    def self.attachment_reflections = { "signed_copy" => AttachmentReflection.new(:has_one_attached) }
    def self.defined_enums = {}
    def self.columns_hash = {}
    def self.reflect_on_all_associations(_macro = nil) = []
    def self.human_attribute_name(name) = name.to_s.humanize
    def self.name = "Contract"

    def signed_copy = Attached.new("LICENSE")
  end

  def test_false_reads_no
    assert_equal "UrgentNo", Auto::DetailField.new(RecordingView.new, Request.new, :urgent).render
  end

  def test_true_reads_yes
    assert_equal "CountersignedYes", Auto::DetailField.new(RecordingView.new, Request.new, :countersigned).render
  end

  # Turbo takes a link to a file with no extension in its name for a page, so the file's
  # link is left to the browser.
  def test_an_attached_file_is_a_link_the_browser_follows
    view = RecordingView.new
    Auto::DetailField.new(view, Contract.new, :signed_copy).render

    assert_equal [ [ "LICENSE", "/files/LICENSE", { class: "link", data: { turbo: false } } ] ], view.links
  end
end
