ActiveAdmin.setup do |config|
  config.site_title = "GZMN · Enquiries"
  config.authentication_method = :authenticate_admin_user!
  config.current_user_method = :current_admin_user
  config.authorization_adapter = "AdminAuthorization"
  config.logout_link_path = :destroy_admin_user_session_path
  config.logout_link_method = :delete
  config.comments = false
  config.batch_actions = false
  config.download_links = false
  config.display_name_methods = [:email, :name]
end

# ActiveAdmin 3 registers comments even when the UI is disabled. Remove all
# actions after its registration so no unused comment routes are exposed.
ActiveAdmin.after_load do |app|
  app.namespaces.each do |namespace|
    namespace.register ActiveAdmin::Comment, as: namespace.comments_registration_name do
      actions :all, except: [:index, :show, :new, :create, :edit, :update, :destroy]
      menu false
    end
  end
end
