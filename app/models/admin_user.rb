class AdminUser < ApplicationRecord
  devise :database_authenticatable, :validatable, :timeoutable
  validates :email, length: { maximum: 254 }
  validates :password_confirmation, presence: true, if: -> { password.present? }
  validate :keep_owner_access
  before_destroy :protect_owner_account

  def self.ransackable_attributes(_auth_object = nil)
    %w[id email owner created_at updated_at]
  end

  def self.ransackable_associations(_auth_object = nil)
    []
  end

  private

  def keep_owner_access
    if persisted? && owner_in_database && !owner?
      errors.add(:owner, "cannot be removed from the owner account")
    end
  end

  def protect_owner_account
    return unless owner_in_database

    errors.add(:base, "The owner account cannot be deleted.")
    throw :abort
  end
end
