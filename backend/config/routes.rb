Rails.application.routes.draw do
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal application boot status on /up.
  get "up" => "rails/health#show", as: :rails_health_check
  get "health" => "health#show"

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
    end
  end

  
  
  # Defines the root path route ("/")
  # root "posts#index"
end
