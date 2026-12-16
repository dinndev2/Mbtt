Rails.application.routes.draw do
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Verify both the application and its database for platform health probes.
  get "health" => "health#show", as: :health_check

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
