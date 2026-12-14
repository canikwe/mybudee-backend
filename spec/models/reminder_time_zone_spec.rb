require 'rails_helper'

# Reminder dates follow the app's time zone (Time.zone, UTC), not the zone the
# machine's clock is set to. Each example sets the machine's zone with TZ and
# checks the reminder a second either side of a UTC midnight.
RSpec.describe Reminder, 'dates around a UTC midnight' do
  MACHINE_ZONES = {
    'behind UTC' => 'America/New_York',
    'ahead of UTC' => 'Asia/Tokyo'
  }.freeze

  def at_utc(time)
    travel_to(Time.find_zone('UTC').parse(time)) { yield }
  end

  MACHINE_ZONES.each do |label, zone|
    context "when the machine clock is set to a zone #{label} (#{zone})" do
      around do |example|
        original = ENV['TZ']
        ENV['TZ'] = zone
        example.run
      ensure
        ENV['TZ'] = original
      end

      describe '#match' do
        # Weekly from 1 November 2026: due on 22 November.
        let(:reminder) { create(:reminder) }

        context 'when it is one second before the due day starts in UTC' do
          it 'is not due' do
            expect(at_utc('2026-11-21 23:59:59') { reminder.reload.match }).to be(false)
          end
        end

        context 'when the due day has just started in UTC' do
          it 'is due' do
            expect(at_utc('2026-11-22 00:00:00') { reminder.reload.match }).to be(true)
          end
        end

        context 'when the due day is about to end in UTC' do
          it 'is due' do
            expect(at_utc('2026-11-22 23:59:59') { reminder.reload.match }).to be(true)
          end
        end

        context 'when the day after has just started in UTC' do
          it 'is not due' do
            expect(at_utc('2026-11-23 00:00:00') { reminder.reload.match }).to be(false)
          end
        end
      end

      describe '#expired' do
        let(:reminder) { create(:reminder, end_date: Date.new(2026, 11, 22)) }

        context 'when the end date is about to end in UTC' do
          it 'is not expired' do
            expect(at_utc('2026-11-22 23:59:59') { reminder.reload.expired }).to be(false)
          end
        end

        context 'when the day after the end date has just started in UTC' do
          it 'is expired' do
            expect(at_utc('2026-11-23 00:00:00') { reminder.reload.expired }).to be(true)
          end
        end
      end

      describe '#resetSnooze' do
        let(:reminder) { create(:reminder, snoozed: true, current: Date.new(2026, 11, 21)) }

        context 'when the snoozed day is about to end in UTC' do
          it 'keeps the reminder snoozed' do
            at_utc('2026-11-21 23:59:59') { reminder.reload.resetSnooze }
            expect(reminder.reload.snoozed).to be(true)
          end
        end

        context 'when the next day has just started in UTC' do
          it 'clears the snooze' do
            at_utc('2026-11-22 00:00:00') { reminder.reload.resetSnooze }
            expect(reminder.reload.snoozed).to be(false)
          end
        end
      end
    end
  end
end
