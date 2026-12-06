Devise.setup do |config|
  require "devise/orm/active_record"
  config.case_insensitive_keys = [:email]
  config.strip_whitespace_keys = [:email]
  config.skip_session_storage = [:http_auth]
  config.stretches = Rails.env.test? ? 1 : 12
  config.password_length = 14..128
  config.timeout_in = 30.minutes
  config.sign_out_via = :delete
  config.navigational_formats = [:html]
  config.responder.error_status = :unprocessable_content
  config.responder.redirect_status = :see_other
end
