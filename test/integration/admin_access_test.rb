require "test_helper"

class AdminAccessTest < ActionDispatch::IntegrationTest
  def create_admin
    AdminUser.create!(email: "owner@example.test", password: "a secure passphrase", password_confirmation: "a secure passphrase")
  end

  def sign_in(admin)
    post admin_user_session_path, params: { admin_user: { email: admin.email, password: "a secure passphrase" } }
    assert_response :redirect
  end

  test "anonymous visitors are redirected from the enquiries area" do
    get admin_contact_submissions_path

    assert_response :redirect
    assert_redirected_to new_admin_user_session_path
  end

  test "admin login throttling applies to format and trailing-slash route variants" do
    ["/admin/login.html", "/admin/login/"].each do |path|
      10.times do
        post path, params: { admin_user: { email: "nobody@example.test", password: "wrong password" } }
        assert_response :unprocessable_content
      end

      post path, params: { admin_user: { email: "nobody@example.test", password: "wrong password" } }
      assert_response :too_many_requests
      assert_equal "900", response.headers["retry-after"]
      Rack::Attack.cache.store.clear
    end
  end

  test "an authenticated admin can see enquiries and hostile message text is escaped" do
    admin = create_admin
    submission = ContactSubmission.create!(
      name: "<b>Ada</b>", email: "ada@example.test", company: "Example",
      message: "<script>alert('xss')</script>", submission_token: "admin-visible-nonce"
    )
    sign_in(admin)

    get admin_contact_submissions_path
    assert_response :success
    assert_match "&lt;b&gt;Ada&lt;/b&gt;", response.body

    get admin_contact_submission_path(submission)
    assert_response :success
    assert_match "&lt;script&gt;alert(&#39;xss&#39;)&lt;/script&gt;", response.body
    assert_no_match %r{<script>alert}, response.body
  end

  test "the admin resource exposes no create, edit, update, or destroy routes" do
    new_path = Rails.application.routes.recognize_path("/admin/contact_submissions/new", method: :get)
    # The member show route treats "new" as an id; there is no route to a new action.
    assert_equal "show", new_path[:action]

    [
      ["/admin/contact_submissions/1/edit", :get],
      ["/admin/contact_submissions/1", :post],
      ["/admin/contact_submissions/1", :patch],
      ["/admin/contact_submissions/1", :delete]
    ].each do |path, method|
      assert_raises(ActionController::RoutingError) { Rails.application.routes.recognize_path(path, method: method) }
    end

    [[:post, "/admin/comments"], [:delete, "/admin/comments/1"]].each do |method, path|
      assert_raises(ActionController::RoutingError) { Rails.application.routes.recognize_path(path, method: method) }
    end
  end

  test "admin authentication has no public signup, reset, or preconfigured account" do
    assert_equal 0, AdminUser.count

    ["/admin/users/sign_up", "/admin/users/password/new"].each do |path|
      assert_raises(ActionController::RoutingError) { Rails.application.routes.recognize_path(path, method: :get) }
    end
  end
end
