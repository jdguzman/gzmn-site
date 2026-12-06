require "test_helper"
require "net/http"
require "timeout"
require "uri"

class TurnstileVerifierTest < ActiveSupport::TestCase
  def with_turnstile_enabled
    enabled = Rails.configuration.x.turnstile_enabled
    secret = ENV["TURNSTILE_SECRET_KEY"]
    Rails.configuration.x.turnstile_enabled = true
    ENV["TURNSTILE_SECRET_KEY"] = "test-secret"
    yield
  ensure
    Rails.configuration.x.turnstile_enabled = enabled
    ENV["TURNSTILE_SECRET_KEY"] = secret
  end

  def verification_response(payload)
    Class.new(Net::HTTPOK) do
      define_method(:initialize) { |body| super("1.1", "200", "OK"); @test_body = body }
      define_method(:body) { @test_body }
    end.new(payload.to_json)
  end

  def with_http_response(response = nil, error: nil)
    original = Net::HTTP.method(:start)
    request_seen = nil
    client = Object.new
    client.define_singleton_method(:request) do |request|
      request_seen = request
      response
    end
    Net::HTTP.define_singleton_method(:start) do |*_args, **_options, &block|
      raise error if error

      block.call(client)
    end
    yield -> { request_seen }
  ensure
    Net::HTTP.define_singleton_method(:start, original)
  end

  test "accepts a successful contact verification for a configured public host" do
    with_turnstile_enabled do
      with_http_response(verification_response("success" => true, "action" => "contact", "hostname" => "localhost")) do |request|
        assert TurnstileVerifier.verify(token: "challenge-token", remote_ip: "203.0.113.10")
        sent = request.call
        form = URI.decode_www_form(sent.body).to_h
        assert_equal "test-secret", form["secret"]
        assert_equal "challenge-token", form["response"]
        assert_equal "203.0.113.10", form["remoteip"]
      end
    end
  end

  test "rejects successful responses for a different action or hostname" do
    with_turnstile_enabled do
      [
        { "success" => true, "action" => "login", "hostname" => "localhost" },
        { "success" => true, "action" => "contact", "hostname" => "attacker.example" }
      ].each do |payload|
        with_http_response(verification_response(payload)) do
          assert_not TurnstileVerifier.verify(token: "challenge-token", remote_ip: "203.0.113.10")
        end
      end
    end
  end

  test "treats a verification timeout as a failed challenge" do
    with_turnstile_enabled do
      with_http_response(error: Timeout::Error.new("timed out")) do
        assert_not TurnstileVerifier.verify(token: "challenge-token", remote_ip: "203.0.113.10")
      end
    end
  end
end
