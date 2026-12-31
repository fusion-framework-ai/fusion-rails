class User::Oauth::ClientMetadata
  include Fetchable

  class NotFound < StandardError; end

  attr_reader :client_id, :client_name, :redirect_uris

  def initialize(client_id:, client_name:, redirect_uris:)
    @client_id, @client_name, @redirect_uris = client_id, client_name, redirect_uris
  end

  def lists_redirect_uri?(redirect_uri)
    requested = URI.parse(redirect_uri.to_s)

    if localhost?(requested.hostname)
      redirect_uris.any? { |listed_redirect_uri| same_but_for_port?(URI.parse(listed_redirect_uri), requested) }
    else
      requested.is_a?(URI::HTTPS) && redirect_uris.include?(redirect_uri)
    end
  rescue URI::InvalidURIError
    false
  end

  private
    def localhost?(host) = host.in?(%w[ localhost 127.0.0.1 ::1 ])

    # A client on the user's own machine listens on whichever port is free.
    def same_but_for_port?(listed, requested)
      [ listed.scheme, listed.host, listed.path ] == [ requested.scheme, requested.host, requested.path ]
    end
end
