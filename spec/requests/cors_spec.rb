require 'rails_helper'

# SEC-010 (#58)
RSpec.describe 'CORS', type: :request, openapi: false do
  let(:site) { 'https://staging--my-budee.netlify.app' }

  def with_env(vars)
    original = vars.keys.to_h { |key| [key, ENV[key]] }
    vars.each { |key, value| ENV[key] = value }
    yield
  ensure
    original.each { |key, value| ENV[key] = value }
  end

  def allowed_origin
    response.headers['Access-Control-Allow-Origin']
  end

  it 'allows a site listed in CORS_ALLOWED_ORIGINS' do
    with_env('CORS_ALLOWED_ORIGINS' => "https://other.example, #{site}") do
      get '/status', headers: { 'Origin' => site }
    end

    expect(allowed_origin).to eq(site)
  end

  it 'refuses a site that is not listed' do
    with_env('CORS_ALLOWED_ORIGINS' => site) do
      get '/status', headers: { 'Origin' => 'https://evil.example' }
    end

    expect(allowed_origin).to be_nil
  end

  it 'answers a preflight from a listed site, and not from another' do
    preflight = { 'Access-Control-Request-Method' => 'POST', 'Access-Control-Request-Headers' => 'authorization,content-type' }

    with_env('CORS_ALLOWED_ORIGINS' => site) do
      options '/api/v1/encounters', headers: preflight.merge('Origin' => site)
      expect(allowed_origin).to eq(site)
      expect(response.headers['Access-Control-Allow-Methods']).to include('POST')

      options '/api/v1/encounters', headers: preflight.merge('Origin' => 'https://evil.example')
      expect(allowed_origin).to be_nil
    end
  end

  it 'adds the header to error responses' do
    with_env('CORS_ALLOWED_ORIGINS' => site) do
      get '/api/v1/profile', headers: { 'Origin' => site }
    end

    expect(response).to have_http_status(:unauthorized)
    expect(allowed_origin).to eq(site)
  end

  # The frontend's Cypress jobs and local sessions call the E2E image from
  # these, with CORS_ALLOWED_ORIGINS unset.
  it 'allows any localhost port outside production' do
    with_env('CORS_ALLOWED_ORIGINS' => nil) do
      ['http://localhost:3000', 'http://127.0.0.1:3193'].each do |origin|
        get '/status', headers: { 'Origin' => origin }

        expect(allowed_origin).to eq(origin)
      end
    end
  end

  it 'allows localhost in production only when it is listed' do
    allow(Rails.env).to receive(:production?).and_return(true)

    with_env('CORS_ALLOWED_ORIGINS' => site) do
      expect(CorsOrigins.allowed?('http://localhost:3000')).to be(false)
      expect(CorsOrigins.allowed?(site)).to be(true)
    end
  end
end
