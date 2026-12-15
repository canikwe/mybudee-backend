class Reminder < ApplicationRecord
  belongs_to :contact
  has_many :encounters

  PERIODS = %w[daily weekly monthly yearly].freeze
  GREGORIAN_REFORM = Date.new(1582, 10, 15)

  validates :start_date, :end_date, presence: true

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

    # Rows saved before end_date was required can lack one.
    return false if self.end_date.nil?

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
    return false if self.start_date.nil? || self.end_date.nil?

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
  # moves to an earlier day (28 February or 4 October) and stays there, since
  # that day exists in every year. Find the interval where that first
  # happens, if any, and jump straight to the end from it.
  def yearly_due_date(start, count)
    clamp = first_clamped_interval(start, count)
    return start.advance(years: count * self.interval) unless clamp

    start.advance(years: clamp * self.interval).advance(years: (count - clamp) * self.interval)
  end

  # The first interval, from 1 to `count`, whose year lacks the start's day,
  # or nil. Ruby's Date is Julian before 15 October 1582, so only two days
  # can go missing:
  # - 29 February, in a common year. RULE-006's due-agreement spec pins
  #   2024-02-29 to 2028-02-28.
  # - 5 to 14 October, which 1582 skipped.
  def first_clamped_interval(start, count)
    return nil if count < 1

    if start.month == 2 && start.day == 29
      first_common_year_interval(start.year, count)
    elsif start.month == 10 && (5..14).cover?(start.day) && start < GREGORIAN_REFORM
      steps, rest = (GREGORIAN_REFORM.year - start.year).divmod(self.interval)
      steps if rest == 0 && steps.between?(1, count)
    end
  end

  # From a leap year, the first interval that lands in a common year. With an
  # interval that isn't a multiple of 4 that's the first one. Otherwise every
  # year it lands in is a multiple of 4, so only a Gregorian century year not
  # divisible by 400 (after 1582) is common; those recur every
  # lcm(interval, 100) years, so at most four need checking.
  def first_common_year_interval(year, count)
    return 1 unless self.interval % 4 == 0

    period = 100 / self.interval.gcd(100)
    offset = (0...period).find { |n| (year + n * self.interval) % 100 == 0 }
    return nil unless offset

    after_reform = [(GREGORIAN_REFORM.year + 1 - year).fdiv(self.interval).ceil, 1].max
    first = offset + [((after_reform - offset).fdiv(period)).ceil, 0].max * period
    first.step(by: period).first(4).find do |n|
      n <= count && (year + n * self.interval) % 400 != 0
    end
  end

end
