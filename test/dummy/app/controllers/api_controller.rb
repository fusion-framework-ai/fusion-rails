class ApiController < ActionController::API
  include ActionController::HttpAuthentication::Token::ControllerMethods
  include Authentication

  private
    def require_authentication
      authenticate_by_bearer_token || request_http_token_authentication
    end
end
