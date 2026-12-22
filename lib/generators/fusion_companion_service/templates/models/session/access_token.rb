# A companion service's access as the session's user: a code the browser carries to the
# service, then the token its server exchanges the code for. Only digests are stored.
class Session::AccessToken < ApplicationRecord
  CODE_LIFETIME = 1.minute
  TOKEN_LIFETIME = 1.hour

  belongs_to :session
  delegate :user, to: :session

  scope :active, -> { where(expires_at: Time.current.., session: Session.active) }
  scope :expired, -> { where(expires_at: ...Time.current) }

  # Known only to the record that made them.
  attr_reader :code, :token

  class << self
    def issue_code(companion_service, code_challenge:)
      issue companion_service.name, code: SecureRandom.base58(32), code_challenge:, expires_at: CODE_LIFETIME.from_now
    end

    # The verifier (PKCE, RFC 7636) makes a stolen code useless in another browser. Finding
    # the code and using it up is one statement, so two requests can't both get a token.
    def exchange(code, code_verifier:)
      token = SecureRandom.base58(32)
      active.where(code_digest: digest(code), code_challenge: challenge_for(code_verifier))
        .update_all(code_digest: nil, token_digest: digest(token), expires_at: TOKEN_LIFETIME.from_now, updated_at: Time.current)
      find_by_token(token)&.tap { it.token = token }
    end

    def find_by_token(token) = active.find_by(token_digest: digest(token))

    def issue(companion_service_name, **attributes)
      expired.delete_all
      create!(companion_service_name:, **attributes)
    end

    def digest(secret) = Digest::SHA256.hexdigest(secret.to_s)

    # RFC 7636's S256, which a service computes with its own library.
    def challenge_for(code_verifier) = Base64.urlsafe_encode64(Digest::SHA256.digest(code_verifier.to_s), padding: false)
  end

  # This token works until its own hour ends, so a request already on its way isn't refused.
  def renew
    session.access_tokens.issue companion_service_name, token: SecureRandom.base58(32), expires_at: TOKEN_LIFETIME.from_now
  end

  def code=(code)
    @code = code
    self.code_digest = self.class.digest(code)
  end

  def token=(token)
    @token = token
    self.token_digest = self.class.digest(token)
  end
end
