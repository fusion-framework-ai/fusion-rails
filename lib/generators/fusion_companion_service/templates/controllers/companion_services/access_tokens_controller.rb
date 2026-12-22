# Where a companion service's server gets its token, and renews it. Not an
# ApplicationController: it reads no session, so there is none to borrow or to require.
class CompanionServices::AccessTokensController < ActionController::API
  include ActionController::HttpAuthentication::Token::ControllerMethods

  rate_limit to: 100, within: 1.minute
  before_action :require_companion_service

  def create
    answer_with @companion_service.access_tokens.exchange(params[:code], code_verifier: params[:code_verifier])
  end

  def update
    answer_with @companion_service.access_tokens.find_by_token(params[:token])&.renew
  end

  private
    def require_companion_service
      @companion_service = authenticate_with_http_token do |secret, _options|
        CompanionService.authenticate_by(name: params[:companion_service_name], secret:)
      end
      @companion_service || request_http_token_authentication
    end

    # Every failure gets the same answer, so a caller learns nothing about which code or
    # token was once good.
    def answer_with(access_token)
      if access_token
        render json: { token: access_token.token, expires_at: access_token.expires_at, user: user_json(access_token.user) }
      else
        request_http_token_authentication
      end
    end

    # A user with no name goes by their email address, which the service is not given.
    def user_json(user)
      { id: user.id, name: (user.name unless user.name == user.email_address), roles: user.effective_roles }
    end
end
