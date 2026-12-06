class ApplicationController < ActionController::Base
  protect_from_forgery with: :exception
  before_action :prevent_admin_caching

  private

  def prevent_admin_caching
    response.headers["Cache-Control"] = "no-store" if request.path.start_with?("/admin")
  end
end
