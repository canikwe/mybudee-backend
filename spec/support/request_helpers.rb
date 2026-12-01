# Helpers for the characterization request specs. See spec/README.md.
module RequestHelpers
  def json
    JSON.parse(response.body)
  end

  # A token the API accepts, signed the same way Api::V1::Authenticatable does.
  def token_for(user)
    JWT.encode({ user_id: user.id }, Rails.application.credentials.JWT_secret, 'HS256')
  end

  def auth_headers(user)
    { 'Authorization' => "Bearer #{token_for(user)}" }
  end

  # Checks a JSON object has exactly these keys, each with a value of one of
  # the given types. Types are Ruby classes as JSON.parse returns them; use
  # BOOLEAN for true/false and add NilClass where null is allowed.
  BOOLEAN = [TrueClass, FalseClass].freeze

  def expect_shape(object, shape)
    expect(object).to be_a(Hash)
    expect(object.keys).to match_array(shape.keys)
    shape.each do |key, types|
      expect(Array(types)).to include(object[key].class),
        "expected #{key.inspect} to be #{Array(types).join(' or ')}, got #{object[key].inspect}"
    end
  end

  USER_SHAPE = {
    'id' => Integer, 'name' => String, 'first_name' => String, 'last_name' => String,
    'avatar' => [String, NilClass], 'bio' => [String, NilClass], 'email' => [String, NilClass],
    'username' => [String, NilClass], 'splash_image' => [String, NilClass]
  }.freeze

  ENCOUNTER_SHAPE = {
    'id' => Integer, 'contact_id' => Integer, 'reminder_id' => [Integer, NilClass],
    'verb' => String, 'details' => [String, NilClass], 'rating' => Integer, 'date' => [String, NilClass]
  }.freeze

  CONTACT_SHAPE = {
    'id' => Integer, 'name' => String, 'first_name' => String, 'last_name' => [String, NilClass],
    'friend_id' => Integer, 'kind' => [String, NilClass], 'details' => [String, NilClass],
    'created_at' => String, 'updated_at' => String, 'encounters' => Array
  }.freeze

  REMINDER_SHAPE = {
    'id' => Integer, 'msg' => String, 'start_date' => String, 'interval' => [Integer, NilClass],
    'period' => [String, NilClass], 'snoozed' => BOOLEAN, 'current' => [String, NilClass],
    'contact_id' => Integer, 'recurring' => BOOLEAN, 'match' => BOOLEAN, 'end_date' => String,
    'priority' => [Integer, NilClass], 'expired' => BOOLEAN, 'contact_name' => String
  }.freeze

  def user_shape = USER_SHAPE
  def encounter_shape = ENCOUNTER_SHAPE
  def contact_shape = CONTACT_SHAPE
  def reminder_shape = REMINDER_SHAPE
end

RSpec.configure do |config|
  config.include RequestHelpers, type: :request
  config.include ActiveSupport::Testing::TimeHelpers
end
