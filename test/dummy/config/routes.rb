Rails.application.routes.draw do
  resource :session, only: %i[ new create destroy ]

  namespace :user do
    resources :access_tokens, only: %i[ index new create destroy ]
  end

  resources :recent_tags, only: %i[ index show ]
  resources :quick_tags, only: %i[ new create ]

  resources :companion_services, only: [], param: :name do
    scope module: :companion_services do
      resource :sign_in, only: :show
      resource :access_token, only: %i[ create update ]
    end
  end
  resources :datasets, only: :show, param: :name, controller: "fusion_rails/datasets"
  AutoController.draw_routes(self)
  # The design system page is drawn in development only; the dummy draws it to test it.
  get "/design_system", to: "auto/design_system#index", as: :design_system unless Rails.env.development?

  root "organizations#index"
end
