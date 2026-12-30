require "net/http"
require "resolv"

# An MCP client that asks to be connected, such as Claude. It names itself by the URL of
# its client ID metadata document, which says what it is called and where a user's
# browser may be sent back to.
class Fusion::Mcp::Client
  LOOPBACK_HOSTS = %w[ localhost 127.0.0.1 ::1 ].freeze
  LIMIT = 64.kilobytes

  class Unknown < StandardError; end

  attr_reader :id, :name

  def self.find(id)
    new(id, fetch(id))
  end

  def initialize(id, document)
    raise Unknown, "The document at #{id} names another client." unless document["client_id"] == id

    @id = id
    @name = document["client_name"].presence || URI.parse(id).host
    @redirect_uris = Array(document["redirect_uris"])
  end

  # A client on the user's own machine listens on whichever port is free, so a loopback
  # address matches whatever its port.
  def returns_to?(address)
    uri = URI.parse(address)
    @redirect_uris.any? do |allowed|
      allowed == address || (uri.host.in?(LOOPBACK_HOSTS) && URI.parse(allowed).then { |known| [ known.scheme, known.host, known.path ] == [ uri.scheme, uri.host, uri.path ] })
    end
  rescue URI::InvalidURIError
    false
  end

  class << self
    private
      def fetch(id)
        uri = URI.parse(id)
        raise Unknown, "A client names itself by an https address with a path." unless uri.is_a?(URI::HTTPS) && uri.path.length > 1
        # The application fetches this address itself, so one inside its own network is refused.
        address = Resolv.getaddresses(uri.host).map { |found| IPAddr.new(found) }
        raise Unknown, "#{uri.host} is not a public address." if address.empty? || address.any? { |ip| ip.private? || ip.loopback? || ip.link_local? }

        response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 3, read_timeout: 3) { |http| http.get(uri.request_uri, "Accept" => "application/json") }
        raise Unknown, "#{id} answered #{response.code}." unless response.is_a?(Net::HTTPOK) && response.body.bytesize <= LIMIT

        JSON.parse(response.body)
      rescue URI::InvalidURIError, JSON::ParserError, SocketError, SystemCallError, Timeout::Error, OpenSSL::SSL::SSLError => error
        raise Unknown, "#{id} could not be read: #{error.message}"
      end
  end
end
