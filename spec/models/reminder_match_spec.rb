require 'rails_helper'

# Reminder#match decides whether a reminder is due today. RULE-006's
# due-agreement spec covers the due dates of each period; this spec covers
# the edges and the cost of an old reminder.
RSpec.describe Reminder, '#match' do
  def match_on(day, reminder)
    travel_to(Date.parse(day).in_time_zone.change(hour: 12)) { reminder.reload.match }
  end

  context "when a recurring reminder's end date is before its start date" do
    let(:reminder) { create(:reminder, start_date: Date.new(2026, 11, 1), end_date: Date.new(2026, 10, 1)) }

    it 'is due on its start date' do
      expect(match_on('2026-11-01', reminder)).to be(true)
    end

    it 'is not due a week later' do
      expect(match_on('2026-11-08', reminder)).to be(false)
    end
  end

  context 'when a reminder does not repeat' do
    let(:reminder) { create(:reminder, recurring: false, period: 'daily', start_date: Date.new(2026, 11, 1)) }

    it 'is due on its start date' do
      expect(match_on('2026-11-01', reminder)).to be(true)
    end

    it 'is not due on any later day' do
      expect(%w[2026-11-02 2026-11-08 2026-12-01].map { |day| match_on(day, reminder) }).to all(be(false))
    end
  end

  context 'when a recurring reminder has not started yet' do
    let(:reminder) { create(:reminder, start_date: Date.new(2026, 11, 1)) }

    it 'is not due' do
      expect(match_on('2026-10-25', reminder)).to be(false)
    end
  end

  context 'when a reminder every 3 months started on 31 August' do
    let(:reminder) do
      create(:reminder, period: 'monthly', interval: 3, start_date: Date.new(2026, 8, 31), end_date: Date.new(2027, 12, 31))
    end

    it 'is due on the last day of each third month, and on no other day' do
      days = (Date.new(2026, 8, 1)..Date.new(2027, 6, 30)).map(&:iso8601)
      due = days.select { |day| match_on(day, reminder) }

      expect(due).to eq(%w[2026-08-31 2026-11-30 2027-02-28 2027-05-31])
    end
  end

  context 'when a daily reminder started years ago' do
    let(:reminder) do
      create(:reminder, period: 'daily', interval: 3, start_date: Date.new(2000, 1, 1), end_date: Date.new(2030, 12, 31))
    end

    # 2026-12-13 is 9843 days (3 x 3281) after 2000-01-01.
    it 'is due on a day a whole number of intervals after the start' do
      expect(match_on('2026-12-13', reminder)).to be(true)
    end

    it 'is not due on the days between' do
      expect(%w[2026-12-14 2026-12-15].map { |day| match_on(day, reminder) }).to all(be(false))
    end

    # Unsaved, because the database's dates stop at 4713 BC. Stepping from the
    # start one day at a time would take about 365 million steps here.
    it 'works out the answer without stepping through every past interval' do
      ancient = build(:reminder, period: 'daily', interval: 1,
                                 start_date: Date.new(-1_000_000, 1, 1), end_date: Date.new(2030, 12, 31))

      result = travel_to(Time.utc(2026, 12, 13, 12)) { Timeout.timeout(1) { ancient.match } }

      expect(result).to be(true)
    end
  end
end
