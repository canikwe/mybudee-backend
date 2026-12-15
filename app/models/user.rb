class User < ApplicationRecord
  # Validations
  validates :email, uniqueness: true,
    unless: Proc.new { |a| a.email.nil? }
  validates :username, uniqueness: true,
    unless: Proc.new { |a| a.username.nil? }
  # Checked only when they change, so a user with an older stored value can
  # still update the rest of their account.
  validate :image_urls_are_web_urls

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

  private

  def image_urls_are_web_urls
    %i[avatar splash_image].each do |field|
      value = self[field]
      next if value.blank? || !will_save_change_to_attribute?(field)

      errors.add(field, 'must be an http or https URL') unless web_url?(value)
    end
  end

  # URI::HTTPS is a URI::HTTP. A URL like "https://user@" parses with an empty host.
  def web_url?(value)
    uri = URI.parse(value)
    uri.is_a?(URI::HTTP) && uri.host.present?
  rescue URI::InvalidURIError
    false
  end

end
