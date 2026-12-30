Rails.application.routes.draw do
  resource :session, only: %i[ new create destroy ]

  namespace :user do
    resources :access_tokens, only: %i[ index new create destroy ]
  end
  namespace :user do
    resource :oauth, only: [ :new, :create, :destroy ] do
      resource :access_token, only: :create, module: :oauth
    end
  end
  get ".well-known/oauth-authorization-server", to: "user/oauth/authorization_servers#show", format: false
  get ".well-known/oauth-protected-resource(/*path)", to: "user/oauth/protected_resources#show", as: :oauth_protected_resource, format: false

  resources :recent_tags, only: %i[ index show ]
  resources :quick_tags, only: %i[ new create ]

  AutoController.draw_routes(self)
  # The design system page is drawn in development only; the dummy draws it to test it.
  get "/design_system", to: "auto/design_system#index", as: :design_system unless Rails.env.development?

  root "organizations#index"
end
