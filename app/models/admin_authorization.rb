class AdminAuthorization < ActiveAdmin::AuthorizationAdapter
  def authorized?(action, subject = nil)
    return false unless user

    case subject
    when normalized(AdminUser)
      return false unless user.owner?
      return false if action == :destroy && subject.is_a?(AdminUser) && subject.owner?

      %i[read new create edit update destroy].include?(action)
    when normalized(ContactSubmission)
      action == :read
    when ActiveAdmin::Page
      return false unless subject.namespace.name == :admin

      case subject.name.downcase
      when "dashboard" then action == :read
      when "my account" then %i[read update_password].include?(action)
      else false
      end
    else
      false
    end
  end

  def scope_collection(collection, action = ActiveAdmin::Auth::READ)
    model = collection.respond_to?(:klass) ? collection.klass : collection
    return collection.none if model == AdminUser && !user&.owner?

    collection
  end
end
