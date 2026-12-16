Rails.application.routes.draw do
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  namespace :api do
    namespace :v1 do
      resources :bundles, only: [:show, :index]
      resources :sessions, only: [:create] do
        collection do
          get :show
          delete :destroy
        end
      end
      resources :places
      get "nearby", to: "nearby#index", as: :nearby
      get "terminals/nearest", to: "terminals#nearest", as: :nearest_terminals
    end
  end

  
  
  # Defines the root path route ("/")
  # root "posts#index"
end
