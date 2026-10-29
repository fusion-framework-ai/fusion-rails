# Who may create an account without an invitation, from config.fusion_user
# (config/initializers/fusion_user.rb).
module User::SignUp
  def self.open? = config.enable_direct_sign_up

  def self.allowed?(email_address)
    domains.empty? || domains.include?(email_address.to_s.split("@").last.to_s.downcase)
  end

  def self.domain_refusal
    "Sign-up is open to addresses at #{domains.to_sentence(last_word_connector: " and ")}."
  end

  def self.domains = Array(config.allowed_sign_up_email_domains).map { |domain| domain.to_s.downcase }

  def self.google_enabled? = config.enable_google_sign_in

  def self.google? = google_enabled? && GoogleSignIn.client_id.present?

  def self.config = Rails.configuration.fusion_user
end
