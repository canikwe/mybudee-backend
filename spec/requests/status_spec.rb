require 'rails_helper'

RSpec.describe 'GET /status', type: :request do
  def with_env(vars)
    original = vars.keys.to_h { |key| [key, ENV[key]] }
    vars.each { |key, value| ENV[key] = value }
    yield
  ensure
    original.each { |key, value| ENV[key] = value }
  end

  it 'responds 200 without a token, with the environment, the deployed commit and the database up' do
    with_env('APP_ENV' => 'staging', 'HEROKU_SLUG_COMMIT' => 'abc1234') { get '/status' }

    expect(response).to have_http_status(:ok)
    expect(JSON.parse(response.body)).to eq(
      'status' => 'ok', 'environment' => 'staging', 'commit' => 'abc1234', 'database' => 'up'
    )
  end

  it 'falls back to the Rails environment and an unknown commit when they are not set' do
    with_env('APP_ENV' => nil, 'HEROKU_SLUG_COMMIT' => nil) { get '/status' }

    expect(JSON.parse(response.body)).to include('environment' => 'test', 'commit' => 'unknown')
  end

  it 'responds 503 and says the database is down when it cannot be reached' do
    allow(ActiveRecord::Base.connection).to receive(:execute).and_raise(ActiveRecord::ConnectionNotEstablished)

    get '/status'

    expect(response).to have_http_status(:service_unavailable)
    expect(JSON.parse(response.body)).to include('status' => 'error', 'database' => 'down')
  end

  it 'returns only the status fields, so no secrets, credentials or user data' do
    create(:user)

    get '/status'

    expect(JSON.parse(response.body).keys).to contain_exactly('status', 'environment', 'commit', 'database')
    expect(response.body).not_to include(Rails.application.credentials.JWT_secret.to_s)
  end
end
