Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  namespace :api do
    resources :employees, only: %i[index show] do
      resources :salary_changes, only: %i[create]
    end
    resources :review_cycles, only: %i[index show create] do
      member do
        get :publication
        post :publish
      end
      resources :raise_rules, only: %i[index]
      resources :raise_rule_batches, only: %i[create]
    end
    resource :filter_options, only: %i[show]
    resource :me, only: %i[show], controller: :me
  end
end
