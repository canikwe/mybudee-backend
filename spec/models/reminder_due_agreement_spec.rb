require 'rails_helper'

# RULE-006: the server and the browser each decide whether a reminder is due
# on a given day. This spec checks the server's answer (Reminder#match).
# canikwe/mybudee-frontend has the same case table in
# src/redux/reducers/dueAgreement.spec.ts and checks the browser's answer, so
# a change on either side fails a test. Both sides keep their current
# behaviour during the migration; the two disagreements are tagged
# legacy_defect.
#
# Keep DUE_AGREEMENT_CASES identical to the frontend's table. `check` is the first and last
# day checked, inclusive.
DUE_AGREEMENT_CASES = [
  {
    name: 'daily, every 2 days, with an end date',
    reminder: { period: 'daily', interval: 2, recurring: true, start_date: '2026-11-01', end_date: '2026-11-07' },
    check: %w[2026-10-31 2026-11-09],
    server_due: %w[2026-11-01 2026-11-03 2026-11-05 2026-11-07],
    browser_due: %w[2026-11-01 2026-11-03 2026-11-05 2026-11-07]
  },
  {
    name: 'weekly, with an end date',
    reminder: { period: 'weekly', interval: 1, recurring: true, start_date: '2026-11-02', end_date: '2026-11-23' },
    check: %w[2026-11-01 2026-11-30],
    server_due: %w[2026-11-02 2026-11-09 2026-11-16 2026-11-23],
    browser_due: %w[2026-11-02 2026-11-09 2026-11-16 2026-11-23]
  },
  {
    name: 'monthly from the 31st, with an end date',
    reminder: { period: 'monthly', interval: 1, recurring: true, start_date: '2026-01-31', end_date: '2026-04-30' },
    check: %w[2026-01-30 2026-05-01],
    server_due: %w[2026-01-31 2026-02-28 2026-03-31 2026-04-30],
    browser_due: %w[2026-01-31 2026-02-28 2026-03-31 2026-04-30]
  },
  {
    name: 'one-off',
    reminder: { period: 'daily', interval: 1, recurring: false, start_date: '2026-11-22', end_date: '2026-11-22' },
    check: %w[2026-11-21 2026-11-23],
    server_due: %w[2026-11-22],
    browser_due: %w[2026-11-22]
  },
  {
    name: 'yearly from 29 February',
    reminder: { period: 'yearly', interval: 1, recurring: true, start_date: '2024-02-29', end_date: '2028-12-31' },
    check: %w[2028-02-27 2028-03-01],
    server_due: %w[2028-02-28],
    browser_due: %w[2028-02-29],
    legacy_defect: true
  },
  {
    name: 'not recurring, with an end after the start',
    reminder: { period: 'daily', interval: 1, recurring: false, start_date: '2026-11-01', end_date: '2026-11-05' },
    check: %w[2026-10-31 2026-11-06],
    server_due: %w[2026-11-01],
    browser_due: %w[2026-11-01 2026-11-02 2026-11-03 2026-11-04 2026-11-05],
    legacy_defect: true
  }
].freeze

RSpec.describe Reminder, '#match agreement with the browser' do
  DUE_AGREEMENT_CASES.each do |c|
    describe c[:name] do
      if c[:legacy_defect]
        it 'RULE-006: the server and browser disagree on the due dates (legacy defect)', :legacy_defect do
          expect(c[:server_due]).not_to eq(c[:browser_due])
        end
      else
        it 'RULE-006: the server and browser agree on the due dates' do
          expect(c[:server_due]).to eq(c[:browser_due])
        end
      end

      tags = c[:legacy_defect] ? [:legacy_defect] : []
      it "RULE-006: the server says it's due on #{c[:server_due].join(', ')} and on no other checked day", *tags do
        reminder = create(:reminder, **c[:reminder])
        first, last = c[:check].map { |day| Date.parse(day) }
        due = (first..last).select do |day|
          travel_to(day.in_time_zone.change(hour: 12)) { reminder.reload.match }
        end.map(&:iso8601)

        expect(due).to eq(c[:server_due])
      end
    end
  end
end
