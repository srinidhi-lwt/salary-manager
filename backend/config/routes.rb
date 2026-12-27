Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  namespace :api do
    resources :employees, only: %i[index show] do
      resources :salary_changes, only: %i[create]
    end
    resource :filter_options, only: %i[show]
    resource :me, only: %i[show], controller: :me
  end
end
