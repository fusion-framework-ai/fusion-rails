# A server on another hostname, such as a reporting server, that reads this application's
# data as the user who opens it. Registered in config/initializers/fusion_user.rb.
class CompanionService
  attr_reader :name

  class << self
    def find_by_name(name) = all.find { it.name == name.to_s }

    def authenticate_by(name:, secret:)
      find_by_name(name).then { it if it&.secret?(secret) }
    end

    # Without an address and a secret it is not registered, so an environment that sets
    # neither has no companion service.
    def all
      Rails.configuration.fusion_user.companion_services.filter_map do |name, settings|
        new(name, **settings) if settings.values_at(:return_to, :secret).all?(&:present?)
      end
    end
  end

  def initialize(name, return_to:, secret:)
    @name, @return_to, @secret = name.to_s, return_to, secret
  end

  def secret?(secret) = ActiveSupport::SecurityUtils.secure_compare(@secret, secret)

  # The registered address, with what the browser carries there.
  def return_address(**params)
    URI(@return_to).tap { it.query = [ it.query, params.to_query ].compact_blank.join("&") }.to_s
  end

  def access_tokens = Session::AccessToken.where(companion_service_name: name)

  private
    # Keeps the secret out of error pages and logs.
    def instance_variables_to_inspect = [ :@name ]
end
