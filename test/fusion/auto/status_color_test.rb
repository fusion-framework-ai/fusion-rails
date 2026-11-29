# frozen_string_literal: true

require "test_helper"
require "active_support/core_ext/module/delegation"
require "active_support/core_ext/enumerable"
require_relative "../../../app/helpers/fusion_helper"
require_relative "../../../app/helpers/auto_helper"
require_relative "../../../app/models/auto/model_introspection"
require_relative "../../../app/models/auto/detail_field"
require_relative "../../../app/models/auto/card_cell"
require_relative "../../../app/models/auto/table_cell"

# The index, the show page and the cards all badge the same values. A model that
# declares self.status_color must colour all three, and an attribute named by
# render_as_badge: must badge in all three even though no enum column holds it.
class AutoStatusColorTest < Minitest::Test
  # Stands in for the view, recording the colour each cell asks the badge for. It
  # includes the real helpers rather than restating them, so a drift in either one
  # fails here instead of passing against a copy.
  class RecordingView
    include FusionHelper
    include AutoHelper

    attr_reader :colors

    def initialize(badged: [])
      @colors = []
      @badged = badged
    end

    def badge(label, color:)
      @colors << color
      label
    end

    # AutoHelper#render_as_badge? reads the declaration off the controller's class.
    def controller
      badged = @badged
      @controller ||= Class.new { define_singleton_method(:render_as_badge) { badged } }.new
    end

    def content_tag(_name, content = nil, _options = nil) = content
    def link_to(*) = nil
    def truncate(value, **) = value
    def auto_record_path(*) = nil
    def url_for(*) = nil
  end

  class Invitation
    def self.defined_enums = { "status" => { "accepted" => "accepted" } }
    def self.columns_hash = {}
    def self.reflect_on_all_associations(_macro = nil) = []
    def self.human_attribute_name(name) = name.to_s.humanize
    def self.status_color(status) = status == "accepted" ? :success : :warning
    def self.name = "Invitation"
    def status = "accepted"
  end

  # A status derived from the clock: no enum column can hold it, so only an explicit
  # render_as_badge declaration makes it a badge.
  class Derived < Invitation
    def self.defined_enums = {}
    def self.lifecycle = nil
    def self.name = "Derived"
    def self.status_color(status) = status == "expired" ? :neutral : :warning
    def status = "expired"
  end

  class Uncoloured < Invitation
    singleton_class.undef_method :status_color
    def self.name = "Uncoloured"
  end

  CELLS = [ Auto::TableCell, Auto::DetailField, Auto::CardCell ].freeze

  def test_an_enum_takes_its_colour_from_the_model_in_every_cell
    CELLS.each do |cell|
      view = RecordingView.new
      cell.new(view, Invitation.new, :status).render

      assert_equal [ :success ], view.colors, "#{cell} did not colour an enum from the model"
    end
  end

  def test_a_declared_attribute_badges_even_though_it_is_no_enum
    CELLS.each do |cell|
      view = RecordingView.new(badged: [ :status ])
      cell.new(view, Derived.new, :status).render

      assert_equal [ :neutral ], view.colors, "#{cell} did not badge a declared attribute"
    end
  end

  def test_an_undeclared_non_enum_is_not_badged
    CELLS.each do |cell|
      view = RecordingView.new
      cell.new(view, Derived.new, :status).render

      assert_empty view.colors, "#{cell} badged an attribute nobody declared"
    end
  end

  def test_falls_back_to_info_when_the_model_declares_no_colour
    view = RecordingView.new
    Auto::DetailField.new(view, Uncoloured.new, :status).render

    assert_equal [ :info ], view.colors
  end
end
