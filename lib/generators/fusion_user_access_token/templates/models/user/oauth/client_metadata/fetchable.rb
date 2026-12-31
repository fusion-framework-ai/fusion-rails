require "net/http"

module User::Oauth::ClientMetadata::Fetchable
  extend ActiveSupport::Concern

  class_methods do
    # A client's ID is the URL of a JSON document that gives its name and its redirect URIs.
    def fetch_by_id!(client_id)
      json = get_json(client_id)

      if json["client_id"] == client_id && json["client_name"].present? && json["redirect_uris"].present?
        new(client_id: client_id, client_name: json["client_name"], redirect_uris: json["redirect_uris"])
      else
        raise User::Oauth::ClientMetadata::NotFound
      end
    rescue URI::InvalidURIError, JSON::ParserError, TypeError, IOError, SocketError, SystemCallError, Timeout::Error, OpenSSL::SSL::SSLError
      raise User::Oauth::ClientMetadata::NotFound
    end

    private
      def get_json(https_url)
        uri = URI.parse(https_url.to_s)

        if uri.is_a?(URI::HTTPS) && uri.path.length > 1
          Net::HTTP.start(uri.host, uri.port, use_ssl: true, ipaddr: public_address_of(uri.host), open_timeout: 3, read_timeout: 3) do |http|
            JSON.parse(http.get(uri.request_uri, "Accept" => "application/json").body)
          end
        else
          raise User::Oauth::ClientMetadata::NotFound
        end
      end

      # The client chooses the URL, so it could name a server that only this application can reach.
      # Net::HTTP looks a host up as it connects, too late to refuse the address.
      def public_address_of(host)
        addresses = Addrinfo.getaddrinfo(host, nil, nil, :STREAM, timeout: 3).map { |addrinfo| IPAddr.new(addrinfo.ip_address) }

        if addresses.none? { |address| address.private? || address.loopback? || address.link_local? }
          addresses.first.to_s
        else
          raise User::Oauth::ClientMetadata::NotFound
        end
      end
  end
end
