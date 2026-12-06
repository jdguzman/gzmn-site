require "test_helper"

class AdminUserTest < ActiveSupport::TestCase
  def admin(attributes = {})
    AdminUser.create!({
      email: "admin-#{SecureRandom.hex(6)}@example.test",
      password: "a secure passphrase",
      password_confirmation: "a secure passphrase"
    }.merge(attributes))
  end

  test "new accounts are regular administrators by default" do
    assert_not AdminUser.new.owner?
    assert_not admin.owner?
  end

  test "an owner cannot be demoted" do
    owner = admin(owner: true)

    assert_not owner.update(owner: false)
    assert owner.reload.owner?
    assert_includes owner.errors[:owner], "cannot be removed from the owner account"
  end

  test "an owner cannot be destroyed" do
    owner = admin(owner: true)

    assert_no_difference("AdminUser.count") { owner.destroy }
    assert AdminUser.exists?(owner.id)
    assert_includes owner.errors[:base], "The owner account cannot be deleted."
  end
end
