require "test_helper"
require "cgi"

class AdminManagementTest < ActionDispatch::IntegrationTest
  PASSWORD = "a secure passphrase"
  NEW_PASSWORD = "an even more secure passphrase"

  def admin(email:, owner: false, password: PASSWORD)
    AdminUser.create!(
      email: email,
      owner: owner,
      password: password,
      password_confirmation: password
    )
  end

  def sign_in(user, password: PASSWORD)
    post admin_user_session_path, params: { admin_user: { email: user.email, password: password } }
    assert_response :redirect
  end

  def csrf_token
    tag = response.body[/<meta[^>]*name="csrf-token"[^>]*>/]
    CGI.unescapeHTML(tag[/content="([^"]+)"/, 1])
  end

  def assert_not_successful
    assert_not response.successful?, "expected an unauthorized request, got #{response.status}"
  end

  test "owners can create regular administrators without granting ownership" do
    sign_in(admin(email: "owner@example.test", owner: true))

    get "/admin"
    assert_response :success
    assert_select 'a[href="/admin/admin_users"]'
    assert_select 'a[href="/admin/my_account"]', "My Account"

    assert_difference("AdminUser.count", 1) do
      post "/admin/admin_users", params: {
        admin_user: {
          email: "new-admin@example.test",
          password: PASSWORD,
          password_confirmation: PASSWORD,
          owner: "1"
        }
      }
    end

    assert_response :redirect
    created = AdminUser.find_by!(email: "new-admin@example.test")
    assert_not created.owner?
  end

  test "administrator records are not exposed through non-HTML responses" do
    owner = admin(email: "owner@example.test", owner: true)
    sign_in(owner)

    %w[json xml csv].each do |format|
      get "/admin/admin_users.#{format}"
      assert_includes [401, 406], response.status
      assert_not_includes response.body, owner.encrypted_password
    end

    get "/admin/admin_users/#{owner.id}.json"
    assert_includes [401, 406], response.status
    assert_not_includes response.body, owner.encrypted_password

    assert_no_difference("AdminUser.count") do
      post "/admin/admin_users.json", params: {
        admin_user: { email: "api@example.test", password: PASSWORD, password_confirmation: PASSWORD }
      }
    end
    assert_response :not_acceptable
  end

  test "owners can edit another regular administrator and blank passwords preserve its credential" do
    owner = admin(email: "owner@example.test", owner: true)
    managed = admin(email: "managed@example.test")
    original_digest = managed.encrypted_password
    sign_in(owner)

    get "/admin/admin_users/#{managed.id}/edit"
    assert_response :success

    patch "/admin/admin_users/#{managed.id}", params: {
      admin_user: {
        email: "renamed@example.test",
        password: "",
        password_confirmation: "",
        owner: "1"
      }
    }

    assert_response :redirect
    managed.reload
    assert_equal "renamed@example.test", managed.email
    assert_equal original_digest, managed.encrypted_password
    assert managed.valid_password?(PASSWORD)
    assert_not managed.owner?
  end

  test "owner password changes for another administrator require a matching nonblank confirmation" do
    owner = admin(email: "owner@example.test", owner: true)
    managed = admin(email: "managed@example.test")
    original_digest = managed.encrypted_password
    sign_in(owner)

    patch "/admin/admin_users/#{managed.id}", params: {
      admin_user: {
        email: managed.email,
        password: NEW_PASSWORD,
        password_confirmation: "does not match"
      }
    }

    # ActiveAdmin redisplays an invalid resource form with its normal 200 response.
    assert_response :success
    assert_equal original_digest, managed.reload.encrypted_password

    patch "/admin/admin_users/#{managed.id}", params: {
      admin_user: {
        email: managed.email,
        password: NEW_PASSWORD,
        password_confirmation: NEW_PASSWORD
      }
    }

    assert_response :redirect
    managed.reload
    assert_not managed.valid_password?(PASSWORD)
    assert managed.valid_password?(NEW_PASSWORD)
  end

  test "owners can delete other regular administrators" do
    owner = admin(email: "owner@example.test", owner: true)
    managed = admin(email: "managed@example.test")
    sign_in(owner)

    assert_difference("AdminUser.count", -1) do
      delete "/admin/admin_users/#{managed.id}"
    end

    assert_response :redirect
    assert_not AdminUser.exists?(managed.id)
  end

  test "owners cannot delete an owner through the generic administrator endpoint" do
    acting_owner = admin(email: "acting-owner@example.test", owner: true)
    protected_owner = admin(email: "protected-owner@example.test", owner: true)
    sign_in(acting_owner)

    assert_no_difference("AdminUser.count") { delete "/admin/admin_users/#{protected_owner.id}" }

    assert_not_successful
    assert AdminUser.exists?(protected_owner.id)
  end

  test "an owner is sent to My Account instead of its generic resource edit page" do
    owner = admin(email: "owner@example.test", owner: true)
    original_email = owner.email
    sign_in(owner)

    get "/admin/admin_users/#{owner.id}/edit"
    assert_response :redirect
    assert_redirected_to "/admin/my_account"

    patch "/admin/admin_users/#{owner.id}", params: {
      admin_user: { email: "attacker@example.test", owner: "0" }
    }

    assert_not_successful
    owner.reload
    assert_equal original_email, owner.email
    assert owner.owner?
  end

  test "nonowners can read enquiries and their own account but cannot manage administrators" do
    regular = admin(email: "regular@example.test")
    target = admin(email: "target@example.test")
    sign_in(regular)

    get "/admin/contact_submissions"
    assert_response :success

    get "/admin/my_account"
    assert_response :success
    assert_equal "no-store", response.headers["Cache-Control"]

    get "/admin/admin_users"
    assert_not_successful
    get "/admin/admin_users/new"
    assert_not_successful
    get "/admin/admin_users/#{target.id}"
    assert_not_successful
    get "/admin/admin_users/#{target.id}/edit"
    assert_not_successful

    assert_no_difference("AdminUser.count") do
      post "/admin/admin_users", params: {
        admin_user: {
          email: "forged-owner@example.test",
          password: PASSWORD,
          password_confirmation: PASSWORD,
          owner: "1"
        }
      }
    end
    assert_not_successful

    original_email = target.email
    assert_no_changes -> { target.reload.email } do
      patch "/admin/admin_users/#{target.id}", params: {
        admin_user: { email: "taken-over@example.test", owner: "1" }
      }
    end
    assert_not_successful
    assert_not target.reload.owner?

    assert_no_difference("AdminUser.count") { delete "/admin/admin_users/#{target.id}" }
    assert_not_successful
  end

  test "My Account rejects wrong current, blank new, and mismatched passwords" do
    user = admin(email: "regular@example.test")
    sign_in(user)

    [
      { current_password: "wrong password", password: NEW_PASSWORD, password_confirmation: NEW_PASSWORD },
      { current_password: PASSWORD, password: "", password_confirmation: "" },
      { current_password: PASSWORD, password: NEW_PASSWORD, password_confirmation: "does not match" }
    ].each do |credentials|
      original_digest = user.reload.encrypted_password
      post "/admin/my_account/update_password", params: { admin_user: credentials }

      assert_response :unprocessable_content
      assert_equal original_digest, user.reload.encrypted_password
      assert user.valid_password?(PASSWORD)
    end
  end

  test "My Account changes only the signed-in user and keeps that session valid" do
    user = admin(email: "regular@example.test")
    another_user = admin(email: "another@example.test", owner: true)
    another_email = another_user.email
    sign_in(user)

    post "/admin/my_account/update_password", params: {
      admin_user: {
        current_password: PASSWORD,
        password: NEW_PASSWORD,
        password_confirmation: NEW_PASSWORD,
        id: another_user.id,
        email: "hijacked@example.test",
        owner: "1"
      }
    }

    assert_response :redirect
    user.reload
    assert_not user.valid_password?(PASSWORD)
    assert user.valid_password?(NEW_PASSWORD)
    assert_equal "regular@example.test", user.email
    assert_not user.owner?
    another_user.reload
    assert_equal another_email, another_user.email
    assert another_user.owner?

    get "/admin/my_account"
    assert_response :success

    delete destroy_admin_user_session_path
    post admin_user_session_path, params: { admin_user: { email: user.email, password: PASSWORD } }
    assert_not_successful
    post admin_user_session_path, params: { admin_user: { email: user.email, password: NEW_PASSWORD } }
    assert_response :redirect
  end

  test "My Account password update is protected by CSRF and never cached" do
    user = admin(email: "regular@example.test")
    sign_in(user)
    previous = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true

    get "/admin/my_account"
    assert_response :success
    assert_equal "no-store", response.headers["Cache-Control"]
    token = csrf_token
    assert token.present?

    original_digest = user.encrypted_password
    post "/admin/my_account/update_password", params: {
      admin_user: { current_password: PASSWORD, password: NEW_PASSWORD, password_confirmation: NEW_PASSWORD }
    }
    assert_response :unprocessable_content
    assert_equal original_digest, user.reload.encrypted_password

    post "/admin/my_account/update_password", params: {
      authenticity_token: token,
      admin_user: { current_password: PASSWORD, password: NEW_PASSWORD, password_confirmation: NEW_PASSWORD }
    }
    assert_response :redirect
    assert user.reload.valid_password?(NEW_PASSWORD)
  ensure
    ActionController::Base.allow_forgery_protection = previous
  end

  test "My Account password throttling covers formatted and trailing-slash variants" do
    user = admin(email: "regular@example.test")
    sign_in(user)

    ["/admin/my_account/update_password.html", "/admin/my_account/update_password/"].each do |path|
      10.times do
        post path, params: {
          admin_user: { current_password: "wrong password", password: NEW_PASSWORD, password_confirmation: NEW_PASSWORD }
        }
        assert_response :unprocessable_content
      end

      post path, params: {
        admin_user: { current_password: "wrong password", password: NEW_PASSWORD, password_confirmation: NEW_PASSWORD }
      }
      assert_response :too_many_requests
      assert_equal "900", response.headers["retry-after"]
      Rack::Attack.cache.store.clear
    end
  end
end
