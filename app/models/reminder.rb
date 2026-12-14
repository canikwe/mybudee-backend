class Reminder < ApplicationRecord
  belongs_to :contact
  has_many :encounters

  PERIODS = %w[daily weekly monthly yearly].freeze
  GREGORIAN_REFORM = Date.new(1582, 10, 15)

  # Without a positive interval and a known period, #match never moves past
  # the start date and loops forever.
  with_options if: :recurring? do
    validates :interval, presence: true, numericality: { only_integer: true, greater_than: 0, allow_nil: true }
    validates :period, presence: true, inclusion: { in: PERIODS, allow_blank: true }
  end

  def friend_id
    self.contact.user_id
  end

  def friend_name
    self.contact.name
  end

  def resetSnooze
    if !self.current.nil? && self.current.to_date < Date.current
      self.update(snoozed: false) if self.snoozed
    end
  end

  def expired
    today = Date.current

    if self.end_date.to_date < today
      return true
    else
      return false
    end
  end

  def contact_name
    self.contact.name
  end


  def match
    self.resetSnooze

    # Rows saved before the validations above can still have bad settings.
    return false if self.recurring == true && !repeat_settings_valid?

    start = self.start_date.to_date
    today = Date.current

    # Due on the start day, even past the end date, and a reminder that
    # doesn't repeat is due on no other day.
    return true if start == today
    return false if start > today || self.recurring != true
    return false if self.end_date.to_date < today

    due_on_repeat?(start, today)
  end

  private

  def repeat_settings_valid?
    self.interval.to_i > 0 && PERIODS.include?(self.period)
  end

  # Whether today is the start date plus a whole number of intervals. Works it
  # out from the count instead of stepping through each interval.
  def due_on_repeat?(start, today)
    case self.period
    when 'daily'
      (today - start).to_i % self.interval == 0
    when 'weekly'
      (today - start).to_i % (7 * self.interval) == 0
    when 'monthly'
      months = (today.year - start.year) * 12 + (today.month - start.month)
      months % self.interval == 0 && start.advance(months: months) == today
    when 'yearly'
      years = today.year - start.year
      years % self.interval == 0 && yearly_due_date(start, years / self.interval) == today
    end
  end

  # The date `count` yearly intervals after the start. Each interval used to
  # be added to the date before, so a date that doesn't exist in a later year
  # moves to an earlier day and stays there: 29 February in a common year
  # (RULE-006's due-agreement spec pins 2028-02-28 from 2024-02-29), and,
  # for starts before the Gregorian reform (15 October 1582), Julian leap
  # days and the days skipped in October 1582. Only those starts can move,
  # so only they step, once per interval; any other start is exact.
  def yearly_due_date(start, count)
    if (start.month == 2 && start.day == 29) || start < GREGORIAN_REFORM
      count.times.reduce(start) { |date, _| date.advance(years: self.interval) }
    else
      start.advance(years: count * self.interval)
    end
  end

end
