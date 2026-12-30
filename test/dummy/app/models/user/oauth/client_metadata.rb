require "net/http"
require "resolv"

class User::Oauth::ClientMetadata
  LOOPBACK_HOSTS = %w[ localhost 127.0.0.1 ::1 ].freeze

  attr_reader :client_id

  class << self
    # A client's ID is the URL of a JSON document that gives its name and its redirect URIs.
    def fetch(client_id)
      new(client_id, document_at(client_id))
    end

    private
      def document_at(client_id)
        url = URI.parse(client_id.to_s)
        return unless url.is_a?(URI::HTTPS) && url.path.length > 1 && (address = public_address_of(url.host))

        connection = Net::HTTP.new(url.host, url.port)
        connection.use_ssl = true
        connection.ipaddr = address
        connection.open_timeout = connection.read_timeout = 3
        response = connection.get(url.request_uri, "Accept" => "application/json")

        JSON.parse(response.body) if response.is_a?(Net::HTTPOK) && response.body.bytesize <= 64.kilobytes
      rescue URI::InvalidURIError, JSON::ParserError, SocketError, SystemCallError, Timeout::Error, OpenSSL::SSL::SSLError
        nil
      end

      # The client chooses the URL, so it could name a server that only this application can reach.
      # Net::HTTP looks a host up as it connects, too late to refuse the address.
      def public_address_of(host)
        addresses = Resolv.getaddresses(host).map { |address| IPAddr.new(address) }

        addresses.first.to_s if addresses.any? && addresses.none? { |address| address.private? || address.loopback? || address.link_local? }
      end
  end

  def initialize(client_id, document)
    @client_id = client_id
    @document = document.is_a?(Hash) ? document : {}
  end

  def valid?
    client_id.present? && @document["client_id"] == client_id && client_name.present? && redirect_uris.any?
  end

  def client_name = @document["client_name"]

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

  private
    def redirect_uris = Array(@document["redirect_uris"])
end
