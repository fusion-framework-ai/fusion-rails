require "net/http"
require "resolv"

class User::Oauth < ApplicationRecord
  CODE_LIFETIME = 5.minutes
  LOOPBACK_HOSTS = %w[ localhost 127.0.0.1 ::1 ].freeze

  attr_accessor :response_type, :code_challenge_method

  belongs_to :user
  belongs_to :access_token, class_name: "User::AccessToken", optional: true

  has_secure_token :code

  before_validation :verify_client_from_its_metadata, on: :create
  validates :code_challenge, presence: true
  validates :response_type, inclusion: { in: %w[ code ] }, on: :create
  validates :code_challenge_method, inclusion: { in: %w[ S256 ] }, on: :create

  scope :unexpired, -> { where(created_at: CODE_LIFETIME.ago..) }

  def self.claim(code: nil, client_id: nil, redirect_uri: nil, code_verifier: nil)
    oauth = unexpired.find_by(code: code, client_id: client_id, redirect_uri: redirect_uri) if code.present?
    code_claimed_once = oauth&.code_challenge_verified_by?(code_verifier) && where(id: oauth.id).where.not(code: nil).update_all(code: nil) == 1

    oauth if code_claimed_once
  end

  def code_challenge_verified_by?(code_verifier)
    code_challenge_of_verifier = Base64.urlsafe_encode64(Digest::SHA256.digest(code_verifier.to_s), padding: false)

    ActiveSupport::SecurityUtils.secure_compare(code_challenge_of_verifier, code_challenge)
  end

  def redirect_uri_verified?
    errors.none? { |error| error.attribute.in?(%i[ client_id redirect_uri ]) }
  end

  def redirect_uri_with(**oauth_response)
    client_address = URI.parse(redirect_uri)
    client_address.query = URI.encode_www_form(URI.decode_www_form(client_address.query.to_s) + oauth_response.compact.to_a)
    client_address.to_s
  end

  private
    def verify_client_from_its_metadata
      metadata = fetch_client_metadata
      return errors.add(:client_id, "is not a client this application can read") unless metadata.is_a?(Hash) && metadata["client_id"] == client_id

      self.client_name = metadata["client_name"].presence || URI.parse(client_id).host
      errors.add(:redirect_uri, "is not an address #{client_name} may be sent back to") unless listed_in?(Array(metadata["redirect_uris"]))
    end

    # A client's ID is the URL of a JSON document that gives its name and its redirect URIs.
    def fetch_client_metadata
      metadata_url = URI.parse(client_id.to_s)
      return unless metadata_url.is_a?(URI::HTTPS) && metadata_url.path.length > 1 && (address = public_address_of(metadata_url.host))

      connection = Net::HTTP.new(metadata_url.host, metadata_url.port)
      connection.use_ssl = true
      connection.ipaddr = address
      connection.open_timeout = connection.read_timeout = 3
      response = connection.get(metadata_url.request_uri, "Accept" => "application/json")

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

    # A client on the user's own machine listens on whichever port is free, so a loopback
    # address matches whatever its port.
    def listed_in?(listed_redirect_uris)
      requested = URI.parse(redirect_uri.to_s)

      listed_redirect_uris.any? do |listed_redirect_uri|
        listed = URI.parse(listed_redirect_uri)
        same_but_for_port = [ listed.scheme, listed.host, listed.path ] == [ requested.scheme, requested.host, requested.path ]

        listed_redirect_uri == redirect_uri || (requested.host.in?(LOOPBACK_HOSTS) && same_but_for_port)
      end
    rescue URI::InvalidURIError
      false
    end
end
