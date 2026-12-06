class SiteController < ApplicationController
  layout "site"

  def index
    response.headers["Cache-Control"] = "no-store"
    @contact_submission = ContactSubmission.new
    @contact_form_token = ContactFormToken.issue(session)
  end
end
