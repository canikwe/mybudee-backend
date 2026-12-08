# Fixed data for the frontend's Cypress end-to-end tests.
#
# Run with:  bin/rails runner spec/e2e/seed.rb
#
# Only touches the E2E user and its records, so it is safe to re-run. It
# refuses to run on production (see AppEnv).
#
# Dates are in 2090 so the backend's own "today" logic (Reminder#match,
# #expired, #resetSnooze) never reaches them. The Cypress tests freeze the
# browser clock at E2E_TODAY.

abort 'spec/e2e/seed.rb must not run on production' if AppEnv.production?

E2E_TODAY = Date.new(2090, 6, 14)

ActiveRecord::Base.transaction do
  # Match the email too, so a renamed E2E user is still cleared.
  User.where(username: 'e2e-robin').or(User.where(email: 'e2e-robin@example.com')).destroy_all

  robin = User.create!(
    first_name: 'Robin',
    last_name: 'Tester',
    username: 'e2e-robin',
    email: 'e2e-robin@example.com',
    password: 'e2e-password-123'
  )

  ada = robin.contacts.create!(first_name: 'Ada', last_name: 'Lovelace', kind: 'Friend')
  robin.contacts.create!(first_name: 'Grace', last_name: 'Hopper', kind: 'Family')

  ada.encounters.create!(verb: 'Called', details: 'Caught up', rating: 4, date: E2E_TODAY - 7)

  ada.reminders.create!(
    msg: 'call',
    start_date: E2E_TODAY,
    end_date: Date.new(2090, 12, 31),
    period: 'weekly',
    interval: 1,
    recurring: true,
    priority: 1
  )
end

puts 'E2E seed loaded: user e2e-robin with contacts Ada Lovelace and Grace Hopper'
