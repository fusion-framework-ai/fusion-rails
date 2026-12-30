require "net/http"
require "resolv"

class User::Oauth::ClientMetadata
  LOOPBACK_HOSTS = %w[ localhost 127.0.0.1 ::1 ].freeze

  class NotFound < StandardError; end

  attr_reader :client_id, :client_name, :redirect_uris

  # A client's ID is the URL of a JSON document that gives its name and its redirect URIs.
  def self.fetch_by_id!(client_id)
    json = fetch_json(client_id) || {}
    names_this_client = client_id.present? && json["client_id"] == client_id
    redirect_uris = Array(json["redirect_uris"])
    raise NotFound unless names_this_client && json["client_name"].present? && redirect_uris.any?

    new(client_id: client_id, client_name: json["client_name"], redirect_uris: redirect_uris)
  end

  def self.fetch_json(url)
    url = URI.parse(url.to_s)
    return unless url.is_a?(URI::HTTPS) && url.path.length > 1 && (address = public_address_of(url.host))

    connection = Net::HTTP.new(url.host, url.port)
    connection.use_ssl = true
    connection.ipaddr = address
    connection.open_timeout = connection.read_timeout = 3
    response = connection.get(url.request_uri, "Accept" => "application/json")
    json = JSON.parse(response.body) if response.is_a?(Net::HTTPOK) && response.body.bytesize <= 64.kilobytes

    json if json.is_a?(Hash)
  rescue URI::InvalidURIError, JSON::ParserError, SocketError, SystemCallError, Timeout::Error, OpenSSL::SSL::SSLError
    nil
  end

  # The client chooses the URL, so it could name a server that only this application can reach.
  # Net::HTTP looks a host up as it connects, too late to refuse the address.
  def self.public_address_of(host)
    addresses = Resolv.getaddresses(host).map { |address| IPAddr.new(address) }

    addresses.first.to_s if addresses.any? && addresses.none? { |address| address.private? || address.loopback? || address.link_local? }
  end

  private_class_method :fetch_json, :public_address_of

  def initialize(client_id:, client_name:, redirect_uris:)
    @client_id, @client_name, @redirect_uris = client_id, client_name, redirect_uris
  end

  # A client on the user's own machine listens on whichever port is free, so a loopback
  # address matches whatever its port.
  def lists_redirect_uri?(redirect_uri)
    requested = URI.parse(redirect_uri.to_s)
    to_loopback = requested.hostname.in?(LOOPBACK_HOSTS)
    return false unless requested.is_a?(URI::HTTPS) || to_loopback

    redirect_uris.any? do |listed_redirect_uri|
      listed = URI.parse(listed_redirect_uri)
      same_but_for_port = [ listed.scheme, listed.host, listed.path ] == [ requested.scheme, requested.host, requested.path ]

      listed_redirect_uri == redirect_uri || (to_loopback && same_but_for_port)
    end
  rescue URI::InvalidURIError
    false
  end
end
