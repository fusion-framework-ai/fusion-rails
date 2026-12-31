require "test_helper"

class User::Oauth::ClientMetadataTest < ActiveSupport::TestCase
  CLAUDE_CODE = "https://claude.ai/oauth/claude-code-client-metadata"

  # VCR replays the HTTP request, and nothing replays the lookup of the host's address.
  setup do
    Addrinfo.singleton_class.alias_method :getaddrinfo_from_the_system, :getaddrinfo
    Addrinfo.define_singleton_method(:getaddrinfo) { |*| [ Addrinfo.ip("160.79.104.10") ] }
  end

  teardown do
    Addrinfo.singleton_class.alias_method :getaddrinfo, :getaddrinfo_from_the_system
    Addrinfo.singleton_class.remove_method :getaddrinfo_from_the_system
  end

  test "a client's metadata is fetched from the URL that is its ID" do
    VCR.use_cassette("user/oauth/client_metadata/claude_code") do
      client_metadata = User::Oauth::ClientMetadata.fetch_by_id!(CLAUDE_CODE)

      assert_equal CLAUDE_CODE, client_metadata.client_id
      assert_equal "Claude Code", client_metadata.client_name
      assert client_metadata.lists_redirect_uri?("http://localhost:53124/callback")
    end
  end

  test "a client whose host has a private address is not fetched" do
    Addrinfo.define_singleton_method(:getaddrinfo) { |*| [ Addrinfo.ip("10.0.0.1") ] }

    assert_raises(User::Oauth::ClientMetadata::NotFound) { User::Oauth::ClientMetadata.fetch_by_id!(CLAUDE_CODE) }
  end

  test "a document that is not a client's metadata is not found" do
    VCR.use_cassette("user/oauth/client_metadata/not_metadata") do
      assert_raises(User::Oauth::ClientMetadata::NotFound) { User::Oauth::ClientMetadata.fetch_by_id!("https://claude.ai/robots.txt") }
    end
  end
end
