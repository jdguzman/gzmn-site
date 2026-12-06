Rails.application.routes.draw do
  root "site#index"
  post "contact", to: "contact_submissions#create", as: :contact_submissions
  get "up", to: "rails/health#show", as: :rails_health_check
  devise_for :admin_users, ActiveAdmin::Devise.config
  ActiveAdmin.routes(self)
end
