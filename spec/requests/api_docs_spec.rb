require 'rails_helper'

# The docs routes themselves stay out of the generated file.
RSpec.describe 'API docs', type: :request, openapi: false do
  let(:openapi) { YAML.load_file(Rails.root.join('docs/api/openapi.yaml')) }

  it 'serves Swagger UI at /api-docs' do
    get '/api-docs/index.html'

    expect(response).to have_http_status(:ok)
    expect(response.body).to include('swagger-ui')
  end

  describe 'Try it out' do
    # Put back the settings saved before the example. Recalculating them here
    # would still see the production stub, which is removed after this hook.
    around do |example|
      saved = Rswag::Ui.config.config_object.deep_dup
      example.run
    ensure
      Rswag::Ui.config.config_object = saved
    end

    it 'is offered outside production' do
      get '/api-docs/index.html'

      expect(response.body).not_to include('supportedSubmitMethods')
    end

    it 'is turned off in production' do
      allow(AppEnv).to receive(:production?).and_return(true)
      ApiDocs.configure_ui(Rswag::Ui.config)

      get '/api-docs/index.html'

      expect(response.body).to include('"supportedSubmitMethods":[]')
    end
  end

  # The specs tagged committed_docs read docs/api/openapi.yaml, so
  # bin/generate-api-docs runs them after it writes a fresh copy.
  it 'serves the OpenAPI file', :committed_docs do
    get '/api-docs/openapi.yaml'

    expect(response).to have_http_status(:ok)
    expect(YAML.safe_load(response.body)['paths']).to eq(openapi['paths'])
  end

  # `resources` routes PUT to the same action as PATCH, so the PATCH entry
  # covers both.
  it 'documents every API route', :committed_docs do
    routes = Rails.application.routes.routes.filter_map do |route|
      path = route.path.spec.to_s.delete_suffix('(.:format)')
      next unless path == '/status' || path.start_with?('/api/')

      verb = route.verb == 'PUT' ? 'patch' : route.verb.downcase
      "#{verb} #{path.gsub(/:(\w+)/, '{\1}')}"
    end.uniq
    documented = openapi['paths'].flat_map { |path, operations| operations.keys.map { |verb| "#{verb} #{path}" } }

    expect(documented).to match_array(routes)
  end

  # Generated clients name their methods after the operation IDs, which come
  # from OpenAPIDocs::OPERATION_IDS in spec/support/openapi.rb.
  it 'gives every route its own operation ID', :committed_docs do
    ids = openapi['paths'].flat_map do |path, operations|
      operations.map { |verb, operation| [operation['operationId'], "#{verb} #{path}"] }
    end

    expect(ids.select { |id, _| id.nil? }.map(&:last)).to be_empty
    expect(ids.map(&:first).tally.select { |_, count| count > 1 }.keys).to be_empty
  end
end
