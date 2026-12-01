FactoryBot.define do
  factory :encounter do
    contact
    verb    { 'called' }
    details { Faker::Lorem.sentence }
    rating  { 3 }
    date    { Date.new(2026, 11, 20) }
  end
end
