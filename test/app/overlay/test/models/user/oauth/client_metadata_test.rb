require "test_helper"

class User::Oauth::ClientMetadataTest < ActiveSupport::TestCase
  CLAUDE_CODE = "https://claude.ai/oauth/claude-code-client-metadata"

  test "a client's metadata is fetched from the URL that is its ID" do
    VCR.use_cassette("user/oauth/client_metadata/claude_code") do
      client_metadata = User::Oauth::ClientMetadata.fetch_by_id!(CLAUDE_CODE)

      assert_equal CLAUDE_CODE, client_metadata.client_id
      assert_equal "Claude Code", client_metadata.client_name
      assert client_metadata.lists_redirect_uri?("http://localhost:53124/callback")
    end
  end

  test "a document that is not a client's metadata is not found" do
    VCR.use_cassette("user/oauth/client_metadata/not_metadata") do
      assert_raises(User::Oauth::ClientMetadata::NotFound) { User::Oauth::ClientMetadata.fetch_by_id!("https://claude.ai/robots.txt") }
    end
  end
end
