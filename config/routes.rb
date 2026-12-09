Rails.application.routes.draw do
  # For details on the DSL available within this file, see https://guides.rubyonrails.org/routing.html
  get 'status', to: 'status#show'

  # Swagger UI and the OpenAPI file. See config/initializers/rswag.rb.
  mount Rswag::Ui::Engine => '/api-docs'
  mount Rswag::Api::Engine => '/api-docs'

  namespace :api do
    namespace :v1 do
      resources :encounters, only: [:create, :destroy]
      resources :users, only: [:index, :show, :create, :update]
      resources :reminders, only: [:create, :update, :destroy]
      resources :contacts, only: [:destroy, :update, :create]
      post '/login', to: 'auth#create'
      get 'profile', to: 'users#profile'
    end
  end
end
