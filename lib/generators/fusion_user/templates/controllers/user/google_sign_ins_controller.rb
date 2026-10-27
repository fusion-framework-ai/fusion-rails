# Where Google sends a person back after signing them in (through the google_sign_in
# gem's callback), with a token for their email address. The active user with that
# address is signed in. An address with no account gets one, since Google has proved
# it belongs to them, as the passcode does when signing up, unless sign-up is closed
# or the address is outside the allowed domains (config.fusion_user).
class User::GoogleSignInsController < ApplicationController
  allow_unauthenticated_access

  def show
    identity = google_identity if User::SignUp.google?
    return refuse("Google didn't sign you in. Please try again.") unless identity&.email_verified?

    if (user = User.active.find_by(email_address: identity.email_address))
      sign_in user
    elsif !User::SignUp.open?
      refuse "You don't have an account. Ask an administrator for an invitation."
    elsif !User::SignUp.allowed?(identity.email_address)
      refuse User::SignUp.domain_refusal
    else
      sign_in User.create!(email_address: identity.email_address, first_name: identity.given_name,
        last_name: identity.family_name, password: SecureRandom.base58(32))
    end
  end

  private
    def sign_in(user)
      start_new_session_for user
      redirect_to after_authentication_url
    end

    def refuse(message)
      redirect_to new_session_path, flash: { google_alert: message }
    end

    def google_identity
      response = (flash[:google_sign_in] || {}).to_h.with_indifferent_access

      if response[:id_token]
        GoogleSignIn::Identity.new(response[:id_token])
      elsif response[:error]
        logger.error "Google sign-in refused: #{response[:error]}"
        nil
      end
    rescue GoogleSignIn::Identity::ValidationError => error
      logger.error "Google sign-in token invalid: #{error.message}"
      nil
    end
end
