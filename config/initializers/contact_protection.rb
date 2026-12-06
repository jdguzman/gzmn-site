Rails.application.configure do
  config.x.public_hosts = ENV.fetch("ALLOWED_HOSTS", ENV.fetch("APP_HOST", "localhost")).split(",").map(&:strip).reject(&:empty?)
  config.x.turnstile_enabled = ENV.fetch("TURNSTILE_ENABLED", Rails.env.production? ? "true" : "false") == "true"
  config.x.turnstile_site_key = ENV["TURNSTILE_SITE_KEY"] if config.x.turnstile_enabled
end

# This application runs one Puma process. The bounded memory store avoids another service.
# Revisit shared rate-limit storage if the deployment ever gains multiple processes/replicas.
Rack::Attack.cache.store = ActiveSupport::Cache::MemoryStore.new(size: 8.megabytes)

# Rails accepts format suffixes and normalizes repeated/trailing slashes.
# Apply limits to every equivalent route spelling.
protected_path = ->(request) { Rack::Utils.unescape_path(request.path).squeeze("/").delete_suffix("/") }
contact_request = ->(request) { request.post? && protected_path.call(request).match?(%r{\A/contact(?:\.[^/]*)?\z}) }
admin_login_request = ->(request) { request.post? && protected_path.call(request).match?(%r{\A/admin/login(?:\.[^/]*)?\z}) }
admin_password_request = ->(request) { request.post? && protected_path.call(request).match?(%r{\A/admin/my_account/update_password(?:\.[^/]*)?\z}) }

Rack::Attack.blocklist("oversized-contact-request") do |request|
  contact_request.call(request) && request.content_length.to_i > 32.kilobytes
end

Rack::Attack.throttle("contact/ip", limit: 5, period: 1.hour) do |request|
  ActionDispatch::Request.new(request.env).remote_ip if contact_request.call(request)
end

Rack::Attack.throttle("admin-login/ip", limit: 10, period: 15.minutes) do |request|
  ActionDispatch::Request.new(request.env).remote_ip if admin_login_request.call(request)
end

Rack::Attack.throttle("admin-password/ip", limit: 10, period: 15.minutes) do |request|
  ActionDispatch::Request.new(request.env).remote_ip if admin_password_request.call(request)
end

Rack::Attack.throttled_responder = lambda do |request|
  period = request.env["rack.attack.match_data"][:period].to_i
  [429, { "content-type" => "text/plain; charset=utf-8", "retry-after" => period.to_s },
    ["Too many attempts. Please wait before trying again."]]
end
