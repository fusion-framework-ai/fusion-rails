# frozen_string_literal: true

require "test_helper"

class FusionSystemTestsVcrTest < ActiveSupport::TestCase
  test "live_provider opens the door to the provider for the block and shuts it after" do
    live_provider do
      refute VCR.turned_on?
      assert WebMock.net_connect_allowed?
    end

    assert VCR.turned_on?
    # VCR answers net_connect_allowed? itself while it is on; read the policy underneath.
    refute WebMock::Config.instance.allow_net_connect
  end

  # The header as webmock hands it to VCR, canonicalised, and no key in the env —
  # so the header filter alone is keeping the key out of the cassette.
  test "a recorded turn keeps the key out of the cassette whatever the env holds" do
    key = ENV.delete("ANTHROPIC_API_KEY")
    interaction = VCR::HTTPInteraction.new(
      VCR::Request.new(:post, "https://api.anthropic.com/v1/messages", "{}", { "X-Api-Key" => [ "sk-ant-secret" ] }),
      VCR::Response.new(VCR::ResponseStatus.new(200, "OK"), {}, "{}"),
      Time.now
    )

    VCR.use_cassette("scrub_probe", record: :all) do |cassette|
      cassette.record_http_interaction(interaction)
    end

    recorded = File.read(scrub_probe)
    assert_includes recorded, "<ANTHROPIC_API_KEY>"
    refute_includes recorded, "sk-ant-secret"
  ensure
    ENV["ANTHROPIC_API_KEY"] = key
    FileUtils.rm_f(scrub_probe)
  end

  test "a recorded dictation keeps the ElevenLabs key out of the cassette whatever the env holds" do
    key = ENV.delete("ELEVENLABS_API_KEY")
    interaction = VCR::HTTPInteraction.new(
      VCR::Request.new(:post, "https://api.elevenlabs.io/v1/speech-to-text", "", { "Xi-Api-Key" => [ "sk_eleven_secret" ] }),
      VCR::Response.new(VCR::ResponseStatus.new(200, "OK"), {}, "{}"),
      Time.now
    )

    VCR.use_cassette("scrub_probe", record: :all) do |cassette|
      cassette.record_http_interaction(interaction)
    end

    recorded = File.read(scrub_probe)
    assert_includes recorded, "<ELEVENLABS_API_KEY>"
    refute_includes recorded, "sk_eleven_secret"
  ensure
    ENV["ELEVENLABS_API_KEY"] = key
    FileUtils.rm_f(scrub_probe)
  end

  test "a recorded turn keeps the provider's organization, cookies and request id out of the cassette" do
    interaction = VCR::HTTPInteraction.new(
      VCR::Request.new(:post, "https://api.anthropic.com/v1/messages", "{}", {}),
      VCR::Response.new(VCR::ResponseStatus.new(200, "OK"), {
        "Anthropic-Organization-Id" => [ "org-secret" ], "Set-Cookie" => [ "session=secret" ],
        "Request-Id" => [ "req_secret" ], "Content-Type" => [ "application/json" ]
      }, "{}"),
      Time.now
    )

    VCR.use_cassette("scrub_probe", record: :all) do |cassette|
      cassette.record_http_interaction(interaction)
    end

    recorded = File.read(scrub_probe)
    %w[ org-secret session=secret req_secret ].each { |value| refute_includes recorded, value }
    assert_includes recorded, "application/json"
  ensure
    FileUtils.rm_f(scrub_probe)
  end

  private
    def scrub_probe = File.join(VCR.configuration.cassette_library_dir, "scrub_probe.yml")
end
