# frozen_string_literal: true

require "dummy_helper"

class UserOauthClientMetadataTest < ActiveSupport::TestCase
  test "a client ID that is not an HTTPS URL with a path, or whose host is a private address, is not fetched" do
    %w[ not-a-url http://claude.example/client https://claude.example https://localhost/client https://127.0.0.1/client
      https://10.0.0.1/client https://169.254.169.254/client https://[::1]/client ].each do |client_id|
      assert_raises(User::Oauth::ClientMetadata::NotFound, client_id) { User::Oauth::ClientMetadata.fetch_by_id!(client_id) }
    end
  end

  test "a redirect URI on the user's own machine matches whatever its port, and any other must be HTTPS and listed exactly" do
    client_metadata = User::Oauth::ClientMetadata.new(client_id: "https://claude.example/client", client_name: "Claude",
      redirect_uris: %w[ http://localhost/callback http://127.0.0.1/callback https://claude.example/callback http://claude.example/callback ])

    %w[ http://localhost:53124/callback http://127.0.0.1:8080/callback https://claude.example/callback ].each do |redirect_uri|
      assert client_metadata.lists_redirect_uri?(redirect_uri), redirect_uri
    end

    %w[ http://localhost:53124/other https://claude.example:8443/callback https://evil.example/callback http://claude.example/callback not-a-url ].each do |redirect_uri|
      assert_not client_metadata.lists_redirect_uri?(redirect_uri), redirect_uri
    end
  end
end
