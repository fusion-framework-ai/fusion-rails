require "net/http"
require "resolv"

# One sign-in of an OAuth client, such as Claude, by a user. The user's browser carries
# the code back to the client, and the client swaps the code for an access token, which
# signs it in as any client of the API. The record then names the token it produced.
class User::Oauth < ApplicationRecord
  CODE_LIFETIME = 5.minutes
  LOOPBACK_HOSTS = %w[ localhost 127.0.0.1 ::1 ].freeze

  belongs_to :user
  belongs_to :access_token, class_name: "User::AccessToken", optional: true

  has_secure_token :code

  enum :permission, { read: "read", write: "write" }, default: :read, prefix: true

  before_validation :read_the_client_document
  validates :code_challenge, presence: true

  # The access token, when the client proves it began this sign-in. A code works once.
  def self.swap(code:, client_id:, redirect_uri:, code_verifier:)
    oauth = where(created_at: CODE_LIFETIME.ago..).find_by(code: code, client_id: client_id, redirect_uri: redirect_uri) if code.present?
    return unless oauth&.began_by?(code_verifier)

    transaction do
      next unless where(id: oauth.id).where.not(code: nil).update_all(code: nil) == 1

      oauth.user.access_tokens.create!(name: oauth.client_name, permission: oauth.permission).tap { |access_token| oauth.update!(access_token: access_token) }
    end
  end

  # A client names itself by the https address of a document that gives its name and
  # the addresses a user's browser may be sent back to. The application fetches that
  # address itself, so one inside its own network is refused.
  def self.client_document(client_id)
    uri = URI.parse(client_id.to_s)
    return unless uri.is_a?(URI::HTTPS) && uri.path.length > 1

    addresses = Resolv.getaddresses(uri.host).map { |address| IPAddr.new(address) }
    return if addresses.empty? || addresses.any? { |address| address.private? || address.loopback? || address.link_local? }

    response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 3, read_timeout: 3) { |http| http.get(uri.request_uri, "Accept" => "application/json") }
    JSON.parse(response.body) if response.is_a?(Net::HTTPOK) && response.body.bytesize <= 64.kilobytes
  rescue URI::InvalidURIError, JSON::ParserError, SocketError, SystemCallError, Timeout::Error, OpenSSL::SSL::SSLError
    nil
  end

  def began_by?(code_verifier)
    ActiveSupport::SecurityUtils.secure_compare(Base64.urlsafe_encode64(Digest::SHA256.digest(code_verifier.to_s), padding: false), code_challenge)
  end

  private
    def read_the_client_document
      document = self.class.client_document(client_id)
      return errors.add(:client_id, "is not a client this application can read") unless document.is_a?(Hash) && document["client_id"] == client_id

      self.client_name = document["client_name"].presence || URI.parse(client_id).host
      errors.add(:redirect_uri, "is not an address #{client_name} may be sent back to") unless returns_to_one_of?(Array(document["redirect_uris"]))
    end

    # A client on the user's own machine listens on whichever port is free, so a loopback
    # address matches whatever its port.
    def returns_to_one_of?(allowed)
      uri = URI.parse(redirect_uri.to_s)
      allowed.any? do |address|
        address == redirect_uri || (uri.host.in?(LOOPBACK_HOSTS) && URI.parse(address).then { |known| [ known.scheme, known.host, known.path ] == [ uri.scheme, uri.host, uri.path ] })
      end
    rescue URI::InvalidURIError
      false
    end
end
