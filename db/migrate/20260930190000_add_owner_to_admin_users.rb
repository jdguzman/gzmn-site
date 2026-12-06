class AddOwnerToAdminUsers < ActiveRecord::Migration[8.1]
  def up
    add_column :admin_users, :owner, :boolean, null: false, default: false

    # The first account was bootstrapped by the operator before user management
    # existed. Preserve that account's ability to administer access.
    execute <<~SQL
      UPDATE admin_users SET owner = TRUE
      WHERE id = (SELECT MIN(id) FROM admin_users)
    SQL
  end

  def down
    remove_column :admin_users, :owner
  end
end
