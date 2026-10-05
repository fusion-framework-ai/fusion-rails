require "test_helper"
require "capybara-playwright-driver"
require_relative "../test_helpers/system_session_test_helper"

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  # Rails owns the :playwright registration, so driver options must be passed through
  # `options:` — a standalone Capybara.register_driver is silently overridden.
  #
  # Headless by default; VISIBLE=1 watches a real browser drive the test, and
  # PLAYWRIGHT_SLOWMO=<ms> slows each step enough to follow (nil is dropped).
  driven_by :playwright, options: {
    browser_type: :chromium,
    headless: ENV["VISIBLE"].blank?,
    slowMo: ENV["PLAYWRIGHT_SLOWMO"]&.to_i,
    playwright_cli_executable_path: Rails.root.join("node_modules/.bin/playwright").to_s
  }

  # Icon-only buttons are named by aria-label, so click_on "New client" finds them.
  Capybara.enable_aria_label = true

  include SystemSessionTestHelper
  include ActionView::RecordIdentifier
end
