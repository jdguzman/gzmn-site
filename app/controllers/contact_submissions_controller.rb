class ContactSubmissionsController < ApplicationController
  layout "site"
  SUCCESS_MESSAGE = "Thanks for getting in touch. Your enquiry has been received."

  def create
    @contact_submission = ContactSubmission.new(submission_params)
    return acknowledge if @contact_submission.website.present?

    nonce = ContactFormToken.verify(params[:form_token], session: session)
    unless nonce
      @contact_submission.errors.add(:base, "Please refresh the page and try sending your enquiry again.")
      return render_form
    end

    return acknowledge if ContactSubmission.exists?(submission_token: nonce)

    @contact_submission.submission_token = nonce
    return render_form unless @contact_submission.valid?

    unless TurnstileVerifier.verify(token: params["cf-turnstile-response"], remote_ip: request.remote_ip)
      @contact_submission.errors.add(:base, "We couldn’t verify your submission. Please try the verification again in a moment.")
      return render_form
    end

    @contact_submission.save!
    acknowledge
  rescue ActiveRecord::RecordNotUnique
    acknowledge
  end

  private

  def submission_params
    params.require(:contact_submission).permit(:name, :email, :company, :message, :website)
  end

  def acknowledge
    redirect_to root_path(anchor: "contact"), notice: SUCCESS_MESSAGE, status: :see_other
  end

  def render_form
    response.headers["Cache-Control"] = "no-store"
    @contact_form_token = ContactFormToken.issue(session)
    render "site/index", status: :unprocessable_content
  end
end
