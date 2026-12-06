require "test_helper"
require "cgi"

class ContactSubmissionsTest < ActionDispatch::IntegrationTest
  def token_from(body)
    tag = body[/<input[^>]*name="form_token"[^>]*>/]
    CGI.unescapeHTML(tag[/value="([^"]+)"/, 1])
  end

  def csrf_token_from(body)
    tag = body[/<input[^>]*name="authenticity_token"[^>]*>/]
    CGI.unescapeHTML(tag[/value="([^"]+)"/, 1])
  end

  def contact_params(token, overrides = {})
    {
      form_token: token,
      contact_submission: {
        name: "Ada Lovelace",
        email: "ada@example.test",
        company: "Analytical Engines",
        message: "I would like to discuss a new product.",
        website: ""
      }.merge(overrides)
    }
  end

  def issued_token
    get root_path
    assert_response :success
    token_from(response.body)
  end

  def with_turnstile_result(result)
    original = TurnstileVerifier.method(:verify)
    TurnstileVerifier.define_singleton_method(:verify) { |token:, remote_ip:| result }
    yield
  ensure
    TurnstileVerifier.define_singleton_method(:verify, original)
  end

  test "a mature, session-bound token persists a valid enquiry" do
    token = issued_token

    travel 3.seconds do
      assert_difference("ContactSubmission.count", 1) do
        post contact_submissions_path, params: contact_params(token)
      end
    end

    assert_response :see_other
    assert_redirected_to root_path(anchor: "contact")
    assert_equal "Ada Lovelace", ContactSubmission.order(:id).last.name
  end

  test "validation errors keep the visitor's entered values" do
    token = issued_token

    travel 3.seconds do
      assert_no_difference("ContactSubmission.count") do
        post contact_submissions_path, params: contact_params(token, email: "wrong", message: "Still interested")
      end
    end

    assert_response :unprocessable_content
    assert_select 'input[name="contact_submission[name]"][value="Ada Lovelace"]'
    assert_select 'input[name="contact_submission[email]"][value="wrong"]'
    assert_select "textarea[name='contact_submission[message]']", "Still interested"
    assert_match "Email is invalid", response.body
  end

  test "honeypot requests receive the normal acknowledgement without storage" do
    token = issued_token

    assert_no_difference("ContactSubmission.count") do
      post contact_submissions_path, params: contact_params(token, website: "https://spam.example")
    end

    assert_response :see_other
    assert_redirected_to root_path(anchor: "contact")
  end

  test "missing, tampered, expired, and cross-session form tokens fail" do
    assert_no_difference("ContactSubmission.count") do
      post contact_submissions_path, params: contact_params(nil)
    end
    assert_response :unprocessable_content

    token = issued_token
    travel 3.seconds do
      assert_no_difference("ContactSubmission.count") do
        post contact_submissions_path, params: contact_params("#{token}tampered")
      end
    end
    assert_response :unprocessable_content

    expired = issued_token
    travel 2.hours do
      assert_no_difference("ContactSubmission.count") do
        post contact_submissions_path, params: contact_params(expired)
      end
    end
    assert_response :unprocessable_content

    first_client = open_session
    first_client.get root_path
    other_token = token_from(first_client.response.body)
    second_client = open_session
    travel 3.seconds do
      assert_no_difference("ContactSubmission.count") do
        second_client.post contact_submissions_path, params: contact_params(other_token)
      end
    end
    assert_response :unprocessable_content
  end

  test "replaying a valid token does not create a duplicate enquiry" do
    token = issued_token

    travel 3.seconds do
      post contact_submissions_path, params: contact_params(token)
      assert_response :see_other
      assert_no_difference("ContactSubmission.count") do
        post contact_submissions_path, params: contact_params(token)
      end
    end

    assert_response :see_other
  end

  test "a failed Turnstile verification leaves no stored enquiry" do
    token = issued_token

    with_turnstile_result(false) do
      travel 3.seconds do
        assert_no_difference("ContactSubmission.count") do
          post contact_submissions_path, params: contact_params(token)
        end
      end
    end

    assert_response :unprocessable_content
    assert_match "couldn’t verify your submission", response.body
  end

  test "server CSRF protection accepts the authenticity token rendered by the form" do
    previous = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    get root_path
    form_token = token_from(response.body)
    csrf_token = csrf_token_from(response.body)

    travel 3.seconds do
      assert_difference("ContactSubmission.count", 1) do
        post contact_submissions_path, params: contact_params(form_token).merge(authenticity_token: csrf_token)
      end
    end

    assert_response :see_other
  ensure
    ActionController::Base.allow_forgery_protection = previous
  end

  test "contact submissions are throttled and the throttle cache is reset for each test" do
    5.times do
      post contact_submissions_path, params: contact_params(nil)
      assert_response :unprocessable_content
    end

    post contact_submissions_path, params: contact_params(nil)
    assert_response :too_many_requests
    assert_equal "3600", response.headers["retry-after"]
  end

  test "contact throttling also applies to format and trailing-slash route variants" do
    ["/contact.html", "/contact/"].each do |path|
      5.times do
        post path, params: contact_params(nil)
        assert_response :unprocessable_content
      end

      post path, params: contact_params(nil)
      assert_response :too_many_requests
      Rack::Attack.cache.store.clear
    end
  end

  test "oversized formatted contact requests are blocked before the controller" do
    post "/contact.html", params: contact_params(nil, message: "m" * 33.kilobytes)

    assert_response :forbidden
  end

  test "health check and homepage remain available with their original content" do
    get rails_health_check_path
    assert_response :success

    get root_path
    assert_response :success
    assert_match "Independent software consultancy", response.body
    assert_match "Your ambition.", response.body
    assert_match "What are you", response.body
  end
end
