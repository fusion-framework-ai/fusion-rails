# The code a user's browser carries back to an MCP client, which the client exchanges
# for an access token. It holds what the user agreed to, signed, and works once.
class Fusion::Mcp::SignInCode
  LIFETIME = 5.minutes

  Grant = Data.define(:user_id, :client_id, :client_name, :redirect_uri, :code_challenge, :write, :id)

  class << self
    def issue(user:, client:, redirect_uri:, code_challenge:, write:)
      verifier.generate({ user_id: user.id, client_id: client.id, client_name: client.name, redirect_uri: redirect_uri,
        code_challenge: code_challenge, write: write, id: SecureRandom.uuid }, expires_in: LIFETIME)
    end

    # The grant, when the client proves it began the sign-in, and nil otherwise.
    def redeem(code, client_id:, redirect_uri:, code_verifier:)
      grant = verifier.verified(code)&.then { |held| Grant.new(**held.symbolize_keys) }
      return unless grant && grant.client_id == client_id && grant.redirect_uri == redirect_uri
      return unless ActiveSupport::SecurityUtils.secure_compare(challenge_of(code_verifier.to_s), grant.code_challenge)

      grant if Rails.cache.write("fusion_mcp/sign_in_code/#{grant.id}", true, unless_exist: true, expires_in: LIFETIME * 2)
    end

    private
      def verifier = Rails.application.message_verifier("fusion_mcp/sign_in_code")
      def challenge_of(code_verifier) = Base64.urlsafe_encode64(Digest::SHA256.digest(code_verifier), padding: false)
  end
end
