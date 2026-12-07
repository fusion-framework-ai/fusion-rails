# frozen_string_literal: true

require "dummy_helper"

# An index caches a row per record. An upgrade of Fusion that changes how a row is drawn,
# such as a badge's corners, must redraw the rows cached before it, though no record
# changed. The dummy runs on a null store, so this test brings its own.
class HtmlCachedRowTest < ActionDispatch::IntegrationTest
  setup do
    Person.create!(first_name: "Ringo", last_name: "Starr", organization: Organization.create!(name: "Apple Corps"))
  end

  test "an upgrade of Fusion redraws the rows cached before it" do
    with_caching do
      sign_in sign_up("admin@example.com", role: :admin)
      get people_path

      drawing_cells_as("Redrawn") do
        get people_path
        assert_no_match "Redrawn", response.body

        upgrading_fusion { get people_path }
        assert_match "Redrawn", response.body
      end
    end
  end

  private

  def sign_in(user)
    post session_path, params: { email_address: user.email_address, password: "a-long-enough-password" }
  end

  def with_caching
    store, caching = Rails.cache, ActionController::Base.perform_caching
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    ActionController::Base.cache_store = Rails.cache
    ActionController::Base.perform_caching = true
    yield
  ensure
    Rails.cache = store
    ActionController::Base.cache_store = store
    ActionController::Base.perform_caching = caching
  end

  # Stands in for a Fusion whose cells draw differently.
  def drawing_cells_as(text)
    render = Auto::TableCell.instance_method(:render)
    Auto::TableCell.define_method(:render) { "<td>#{text}</td>".html_safe }
    yield
  ensure
    Auto::TableCell.define_method(:render, render)
  end

  # Stands in for an upgrade: Fusion's views digest changes with its code.
  def upgrading_fusion
    digest = FusionRails.method(:views_digest)
    FusionRails.define_singleton_method(:views_digest) { "upgraded" }
    yield
  ensure
    FusionRails.define_singleton_method(:views_digest, digest)
  end
end
