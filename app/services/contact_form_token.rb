class ContactFormToken
  PURPOSE = "contact-form".freeze
  MINIMUM_AGE = 2.seconds
  LIFETIME = 1.hour

  def self.issue(session)
    session[:contact_form_session] ||= SecureRandom.hex(24)
    Rails.application.message_verifier(PURPOSE).generate(
      { "session" => session[:contact_form_session], "nonce" => SecureRandom.hex(24), "issued_at" => Time.current.to_i },
      purpose: PURPOSE, expires_in: LIFETIME
    )
  end

  def self.verify(token, session:)
    return if !token.is_a?(String) || token.bytesize > 2048

    payload = Rails.application.message_verifier(PURPOSE).verified(token, purpose: PURPOSE)
    return unless payload.is_a?(Hash) && session[:contact_form_session].present?
    return unless payload["session"].is_a?(String) && ActiveSupport::SecurityUtils.secure_compare(payload["session"], session[:contact_form_session])
    return unless payload["issued_at"].is_a?(Integer)
    return if Time.current.to_i - payload["issued_at"] < MINIMUM_AGE

    payload["nonce"] if payload["nonce"].is_a?(String)
  end
end
