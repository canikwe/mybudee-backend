FactoryBot.define do
  factory :reminder do
    contact
    msg        { 'call' }
    start_date { Date.new(2026, 11, 1) }
    end_date   { Date.new(2026, 12, 31) }
    period     { 'weekly' }
    interval   { 1 }
    recurring  { true }
    priority   { 2 }
  end
end
