class ContactSubmission < ApplicationRecord
  attr_accessor :website

  normalizes :name, :company, :message, with: ->(value) { value.strip }
  normalizes :email, with: ->(value) { value.strip.downcase }

  validates :name, presence: true, length: { maximum: 120 }
  validates :email, presence: true, length: { maximum: 254 }, format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :company, length: { maximum: 160 }
  validates :message, presence: true, length: { maximum: 5000 }
  validates :submission_token, presence: true, uniqueness: true

  def self.ransackable_attributes(_auth_object = nil)
    %w[id name email company created_at]
  end

  def self.ransackable_associations(_auth_object = nil)
    []
  end
end
