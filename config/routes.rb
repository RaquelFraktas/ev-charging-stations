Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  namespace :api do
    get "config", to: "config#show"
    get "places", to: "places#index"
    resources :trips, only: %i[create show] do
      member do
        post :plan
        post :ask
      end
    end
  end
end
