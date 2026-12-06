ActiveAdmin.register_page "My Account" do
  menu priority: 3

  content title: "My Account" do
    render partial: "admin/my_account/password_form"
  end

  page_action :update_password, method: :post do
    password_attributes = params.require(:admin_user).permit(
      :current_password,
      :password,
      :password_confirmation
    ).to_h.symbolize_keys

    add_missing_password_errors(password_attributes)

    if current_admin_user.errors.empty? && current_admin_user.update_with_password(password_attributes)
      bypass_sign_in(current_admin_user)
      redirect_to admin_my_account_path, notice: "Your password has been changed."
    else
      render "active_admin/page/index", status: :unprocessable_content
    end
  end

  controller do
    private

    def add_missing_password_errors(password_attributes)
      current_admin_user.errors.add(:current_password, "can't be blank") if password_attributes[:current_password].blank?
      current_admin_user.errors.add(:password, "can't be blank") if password_attributes[:password].blank?
      if password_attributes[:password_confirmation].blank?
        current_admin_user.errors.add(:password_confirmation, "can't be blank")
      end
    end
  end
end
