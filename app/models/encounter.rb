class Encounter < ApplicationRecord
  belongs_to :contact
  belongs_to :reminder, optional: true

  validates :verb, presence: true
  validate :reminder_belongs_to_contacts_owner

  private

  # A reminder_id that matches no reminder, or names another user's reminder,
  # fails the same way, so the error doesn't reveal which.
  def reminder_belongs_to_contacts_owner
    # An unknown contact already fails "Contact must exist".
    return if reminder_id.blank? || contact.nil?
    return if reminder&.contact&.user_id == contact.user_id

    errors.add(:reminder, :required)
  end
end
