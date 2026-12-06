ActiveAdmin.register AdminUser do
  menu label: "Admin Users", priority: 2
  config.batch_actions = false
  config.sort_order = "email_asc"

  permit_params :email, :password, :password_confirmation

  filter :email
  filter :created_at

  index download_links: false do
    column :email
    column("Role") { |admin_user| admin_user.owner? ? "Owner" : "Administrator" }
    column("Created", :created_at)
    actions
  end

  show do
    attributes_table do
      row :email
      row("Role") { resource.owner? ? "Owner" : "Administrator" }
      row("Created") { resource.created_at }
      row("Last updated") { resource.updated_at }
    end
  end

  form do |form|
    form.inputs "Administrator details" do
      form.input :email
      form.input :password,
                 hint: form.object.new_record? ? "Passwords must be at least 14 characters." : "Leave blank to keep the current password. Passwords must be at least 14 characters.",
                 input_html: { value: nil, minlength: 14, autocomplete: "new-password" }
      form.input :password_confirmation,
                 required: form.object.new_record?,
                 hint: "Required when setting a password.",
                 input_html: { value: nil, minlength: 14, autocomplete: "new-password" }
    end
    para "Set the password manually. No invitation email is sent."
    form.actions
  end

  controller do
    before_action :require_html_response
    before_action :redirect_owner_account_management, only: %i[edit update destroy]

    # Devise deliberately ignores a blank password. Removing these keys as
    # well keeps the update explicit and avoids validating a blank confirmation.
    def resource_params
      super.tap do |attributes|
        password_attributes = attributes.first
        next unless password_attributes[:password].blank?

        password_attributes.delete(:password)
        password_attributes.delete(:password_confirmation)
      end
    end

    private

    # Account management is an HTML interface; do not expose the model through
    # ActiveAdmin's default JSON, XML or CSV responses.
    def require_html_response
      head :not_acceptable unless request.format.html?
    end

    def redirect_owner_account_management
      return unless resource.owner?

      if resource == current_admin_user
        redirect_to admin_my_account_path,
                    alert: "Use My Account to change your password."
      else
        redirect_to admin_admin_users_path,
                    alert: "Owner accounts cannot be managed here."
      end
    end
  end
end
