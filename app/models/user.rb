class User < ApplicationRecord
  # Validations
  validates :email, uniqueness: true,
    unless: Proc.new { |a| a.email.nil? }
  validates :username, uniqueness: true,
    unless: Proc.new { |a| a.username.nil? }
  # Checked only when they change, so a user with an older stored value can
  # still update the rest of their account.
  WEB_URL = { with: %r{\Ahttps?://[^\s/?#]+\S*\z}i, message: 'must be an http or https URL' }.freeze
  validates :avatar, format: WEB_URL, allow_blank: true, if: :will_save_change_to_avatar?
  validates :splash_image, format: WEB_URL, allow_blank: true, if: :will_save_change_to_splash_image?

# Associations
  has_many :contacts, dependent: :destroy
  has_many :reminders, through: :contacts
  has_many :encounters, through: :contacts
  # has_one_attached :photo

# Authentication
  has_secure_password

# Custom Methods
  def name
    "#{self.first_name} #{self.last_name}"
  end

end
