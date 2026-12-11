# frozen_string_literal: true

# The recording setup every fusion app's suite shares, required from the host's
# test_helper rather than pasted into it. Pasted, it was a copy with two owners:
# a filter added here for a new provider reached exactly the apps somebody
# remembered to carry it to. Required, `bundle update` delivers it.
#
# Loaded on purpose by the application, never by the railtie — vcr and webmock
# are the app's test-group gems, and this gem must not assume them at boot.

require "vcr"

VCR.configure do |config|
  config.cassette_library_dir = "test/vcr_cassettes"
  config.hook_into :webmock
  config.allow_http_connections_when_no_cassette = false
  # Playwright drives the app over localhost; only third-party HTTP is recorded.
  config.ignore_localhost = true

  # Keep secrets out of recorded cassettes.
  config.filter_sensitive_data("<OPENAI_API_KEY>") { ENV["OPENAI_API_KEY"] }
  config.filter_sensitive_data("<OPENAI_AUTHORIZATION>") do |interaction|
    interaction.request.headers["Authorization"]&.first
  end
  config.filter_sensitive_data("<ANTHROPIC_API_KEY>") { ENV["ANTHROPIC_API_KEY"] }
  # Header names reach VCR canonicalised by webmock, so the cassette holds X-Api-Key.
  config.filter_sensitive_data("<ANTHROPIC_API_KEY>") do |interaction|
    interaction.request.headers["X-Api-Key"]&.first
  end
  config.filter_sensitive_data("<GEMINI_API_KEY>") { ENV["GEMINI_API_KEY"] }
  config.filter_sensitive_data("<GEMINI_API_KEY>") do |interaction|
    interaction.request.headers["X-Goog-Api-Key"]&.first
  end
  config.filter_sensitive_data("<ELEVENLABS_API_KEY>") { ENV["ELEVENLABS_API_KEY"] }
  config.filter_sensitive_data("<ELEVENLABS_API_KEY>") do |interaction|
    interaction.request.headers["Xi-Api-Key"]&.first
  end

  # A provider's response names the account that made the request: its organization,
  # a cookie for its session and an id its support can trace. None is needed to replay.
  unrecorded = %w[ anthropic-organization-id set-cookie request-id ]
  config.before_record do |interaction|
    interaction.response.headers.reject! { |name, _| unrecorded.include?(name.downcase) }
  end
end

# VCR hooks webmock but doesn't install its minitest reset hook, so stubbed-request
# history would otherwise accumulate across tests and break assert_requested counts.
module ActiveSupport
  class TestCase
    teardown { WebMock.reset! }

    # A test that talks to the provider for real, nothing recorded. Two doors: VCR
    # refuses real HTTP outside a cassette while it is on, and with it off WebMock's
    # own policy refuses instead — so this opens both for the block and shuts both
    # after. Gate on the key first: without one the provider rejects the turn and
    # every assertion waits out its timeout.
    def live_provider
      VCR.turned_off do
        WebMock.allow_net_connect!
        yield
      ensure
        WebMock.disable_net_connect!
      end
    end
  end
end
