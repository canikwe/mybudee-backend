FactoryBot.define do
  factory :contact do
    user
    first_name { Faker::Name.first_name }
    last_name  { Faker::Name.last_name }
    kind       { 'Friend' }
    details    { Faker::Lorem.sentence }
  end
end
