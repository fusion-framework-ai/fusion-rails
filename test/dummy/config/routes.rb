Rails.application.routes.draw do
  resource :session, only: %i[ new create destroy ]

  namespace :user do
    resources :access_tokens, only: %i[ index new create destroy ]
  end

  AutoController.draw_routes(self)

  root "organizations#index"
end
