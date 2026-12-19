# frozen_string_literal: true

require "test_helper"
require "active_support/core_ext/module/delegation"
require "active_support/core_ext/enumerable"
require "active_support/core_ext/object/blank"
require_relative "../../../app/helpers/fusion_helper"
require_relative "../../../app/helpers/auto_helper"
require_relative "../../../app/models/auto/model_introspection"
require_relative "../../../app/models/auto/card_cell"

# An attachment on a card reads as the file, by name, to download, as it does in the
# table and on the record's page.
class AutoCardCellTest < Minitest::Test
  class RecordingView
    include FusionHelper
    include AutoHelper

    attr_reader :links

    def initialize
      @links = []
    end

    def controller
      @controller ||= Class.new { define_singleton_method(:render_as_badge) { [] } }.new
    end

    def content_tag(_name, content = nil, _options = nil) = content
    def link_to(text, url, **options)
      @links << [ text, url, options ]
      text
    end
    def truncate(value, **) = value
    def auto_record_path(*) = nil
    def url_for(attached) = "/files/#{attached.filename}"
  end

  Attached = Struct.new(:filename) do
    def attached? = !filename.nil?
    def present? = attached?
  end

  AttachmentReflection = Struct.new(:macro)

  class Contract
    def self.attachment_reflections = { "signed_copy" => AttachmentReflection.new(:has_one_attached) }
    def self.defined_enums = {}
    def self.columns_hash = {}
    def self.reflect_on_all_associations(_macro = nil) = []
    def self.name = "Contract"

    def initialize(filename) = @filename = filename
    def signed_copy = Attached.new(@filename)
    def countersigned = false
  end

  def test_an_attached_file_shows_as_a_link_to_it_by_name
    view = RecordingView.new
    rendered = Auto::CardCell.new(view, Contract.new("contract.pdf"), :signed_copy).render

    assert_equal "contract.pdf", rendered
    assert_equal [ [ "contract.pdf", "/files/contract.pdf", { class: "link", data: { turbo: false } } ] ], view.links
  end

  def test_no_file_attached_shows_a_dash
    view = RecordingView.new
    rendered = Auto::CardCell.new(view, Contract.new(nil), :signed_copy).render

    assert_equal "—", rendered
    assert_empty view.links
  end

  def test_false_reads_no
    assert_equal "No", Auto::CardCell.new(RecordingView.new, Contract.new(nil), :countersigned).render
  end
end
