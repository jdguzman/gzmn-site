require "net/http"
require "json"

class TurnstileVerifier
  ENDPOINT = URI("https://challenges.cloudflare.com/turnstile/v0/siteverify")

  def self.verify(token:, remote_ip:)
    return true unless Rails.configuration.x.turnstile_enabled
    secret = ENV["TURNSTILE_SECRET_KEY"]
    return false if secret.blank? || !token.is_a?(String) || token.blank? || token.bytesize > 2048

    request = Net::HTTP::Post.new(ENDPOINT)
    request.set_form_data(secret: secret, response: token, remoteip: remote_ip)
    response = Net::HTTP.start(ENDPOINT.host, ENDPOINT.port, use_ssl: true,
      open_timeout: 3, read_timeout: 4, write_timeout: 3, max_retries: 0) { |http| http.request(request) }
    return false unless response.is_a?(Net::HTTPSuccess)

    result = JSON.parse(response.body)
    result.is_a?(Hash) && result["success"] == true && result["action"] == "contact" &&
      Rails.configuration.x.public_hosts.include?(result["hostname"])
  rescue JSON::ParserError, IOError, SystemCallError, Timeout::Error, OpenSSL::SSL::SSLError, Net::HTTPBadResponse
    Rails.logger.warn("Contact verification service unavailable")
    false
  end
end
