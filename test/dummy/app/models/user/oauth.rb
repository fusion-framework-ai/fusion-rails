class User::Oauth < ApplicationRecord
  CODE_LIFETIME = 5.minutes

  attr_accessor :response_type, :code_challenge_method

  belongs_to :user
  belongs_to :access_token, class_name: "User::AccessToken", optional: true

  has_secure_token :code

  composed_of :client_metadata, class_name: "User::Oauth::ClientMetadata", mapping: { client_id: :client_id }, constructor: :fetch

  before_validation(on: :create) { self.client_name = client_metadata.client_name }
  validate :client_metadata_lists_redirect_uri, on: :create
  validates :code_challenge, presence: true
  validates :response_type, inclusion: { in: %w[ code ] }, on: :create
  validates :code_challenge_method, inclusion: { in: %w[ S256 ] }, on: :create

  scope :active, -> { where(created_at: CODE_LIFETIME.ago.., access_token: nil) }

  def code_challenge_verified_by?(code_verifier)
    ActiveSupport::SecurityUtils.secure_compare(code_challenge_for(code_verifier), code_challenge)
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
    def code_challenge_for(code_verifier)
      Base64.urlsafe_encode64(Digest::SHA256.digest(code_verifier.to_s), padding: false)
    end

    def client_metadata_lists_redirect_uri
      if !client_metadata.valid?
        errors.add(:client_id, "is not a client this application can read")
      elsif !client_metadata.lists_redirect_uri?(redirect_uri)
        errors.add(:redirect_uri, "is not an address #{client_name} may be sent back to")
      end
    end
end
