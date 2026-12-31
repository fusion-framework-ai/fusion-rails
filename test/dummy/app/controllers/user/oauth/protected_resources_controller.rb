class User::Oauth::ProtectedResourcesController < ActionController::API
  def show
    render json: {
      resource: [ request.base_url, params[:path] ].compact.join("/"),
      authorization_servers: [ request.base_url ],
      bearer_methods_supported: %w[ header ]
    }
  end
end
