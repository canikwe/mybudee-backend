require 'rails_helper'
require 'open3'

# SEC-010 (#58). The HTTPS redirect is only in the production stack, so this
# boots the app in production mode and sends the requests there.
RSpec.describe 'HTTPS in production' do
  let(:site) { 'https://staging--my-budee.netlify.app' }

  let(:script) do
    <<~RUBY
      site = ENV.fetch('CORS_ALLOWED_ORIGINS')
      preflight = { 'HTTP_ORIGIN' => site, 'HTTP_ACCESS_CONTROL_REQUEST_METHOD' => 'POST' }
      app = Rack::MockRequest.new(Rails.application)
      responses = {
        http_preflight: app.request('OPTIONS', 'http://api.example/api/v1/encounters', preflight),
        https_preflight: app.request('OPTIONS', 'https://api.example/api/v1/encounters', preflight),
        http_request: app.get('http://api.example/api/v1/profile'),
        http_status: app.get('http://api.example/status'),
        https_not_found: app.get('https://api.example/nope', 'HTTP_ORIGIN' => site)
      }
      puts 'RESULT ' + responses.transform_values { |r|
        { status: r.status, location: r['location'], allowed_origin: r['access-control-allow-origin'] }
      }.to_json
    RUBY
  end

  def run_in_production(env)
    Open3.capture2e(
      { 'RAILS_ENV' => 'production', 'DATABASE_URL' => ENV.fetch('DATABASE_URL', 'postgres:///myNetwork-backend_test') }.merge(env),
      'bin/rails', 'runner', script, chdir: Rails.root.to_s
    )
  end

  it 'redirects every HTTP request except /status, and keeps CORS headers on preflights and errors' do
    output, = run_in_production('CORS_ALLOWED_ORIGINS' => site)
    result = output[/^RESULT (.*)$/, 1]
    expect(result).to be_present, output
    responses = JSON.parse(result)

    expect(responses['http_preflight']).to include('status' => 308, 'location' => 'https://api.example/api/v1/encounters')
    expect(responses['http_request']).to include('status' => 301, 'location' => 'https://api.example/api/v1/profile')
    expect(responses['http_status']).to include('status' => 200, 'location' => nil)
    expect(responses['https_preflight']).to include('status' => 200, 'allowed_origin' => site)
    expect(responses['https_not_found']).to include('status' => 404, 'allowed_origin' => site)
  end

  it 'refuses to start without CORS_ALLOWED_ORIGINS' do
    output, status = run_in_production('CORS_ALLOWED_ORIGINS' => nil)

    expect(status).not_to be_success
    expect(output).to include('CORS_ALLOWED_ORIGINS is not set')
  end
end
