# Writes the OpenAPI file from the request specs. It only runs with
# OPENAPI=1, so a plain `bundle exec rspec` leaves the file alone. Use
# bin/generate-api-docs, which writes a fresh file (to OPENAPI_PATH) and then
# replaces docs/api/openapi.yaml.
#
# CI regenerates the file and fails if it differs from the committed one.
return unless ENV['OPENAPI']

require 'rspec/openapi'

module OpenAPIDocs
  # Routes are grouped by the path segment after /api/v1, with these
  # exceptions, rather than by controller class name.
  TAGS = { 'login' => 'Auth', 'profile' => 'Users' }.freeze

  UNAUTHORIZED_EXAMPLE = { message: 'Please log in' }.freeze

  module_function

  # The spec arrives with symbol keys.
  def post_process(spec)
    spec.fetch(:paths, {}).each do |path, operations|
      resource = path.to_s.delete_prefix('/api/v1').split('/')[1]
      operations.each_value do |operation|
        next unless operation.is_a?(Hash)

        operation[:tags] = [TAGS.fetch(resource, resource.capitalize)]
        name_responses(operation)
        mark_protected(operation)
      end
    end

    %i[paths components].each { |key| spec[key] = deep_sort(spec[key]) if spec.key?(key) }
  end

  # By default a response takes the name of whichever spec ran last, which
  # changes with the random spec order. Name it by its status instead.
  def name_responses(operation)
    operation.fetch(:responses, {}).each do |status, response|
      response[:description] = Rack::Utils::HTTP_STATUS_CODES.fetch(status.to_s.to_i)
    end
  end

  # A route the specs show answering 401 without a token needs one, so it is
  # marked as protected and its 401 body is shown. Routes that never answer
  # 401 stay public in the docs.
  def mark_protected(operation)
    unauthorized = operation.dig(:responses, :'401')
    return unless unauthorized

    operation[:security] = [{ bearerAuth: [] }]
    unauthorized.dig(:content, :'application/json')&.store(:example, UNAUTHORIZED_EXAMPLE)
  end

  # Properties otherwise come in the order the specs first sent them, which
  # also changes with the spec order.
  def deep_sort(value)
    case value
    when Hash then value.sort_by { |key, _| key.to_s }.to_h.transform_values { |v| deep_sort(v) }
    when Array then value.map { |v| deep_sort(v) }
    else value
    end
  end
end

RSpec::OpenAPI.path = ENV.fetch('OPENAPI_PATH', 'docs/api/openapi.yaml')
RSpec::OpenAPI.title = 'myBudee API'
RSpec::OpenAPI.application_version = 'v1'
RSpec::OpenAPI.openapi_version = '3.0.3'
RSpec::OpenAPI.comment = <<~COMMENT
  Generated from the request specs by rspec-openapi. Don't edit by hand;
  regenerate with:
    bin/generate-api-docs
COMMENT

# Relative, so the Swagger UI on each environment sends requests to that
# same environment.
RSpec::OpenAPI.servers = [{ url: '/' }]

RSpec::OpenAPI.security_schemes = {
  'bearerAuth' => {
    description: 'The token from POST /api/v1/login.',
    type: 'http',
    scheme: 'bearer',
    bearerFormat: 'JWT'
  }
}

# Recorded examples would hold Faker data that changes every run, and login
# responses would hold real tokens signed with the app's JWT secret. Keep
# only the schemas.
RSpec::OpenAPI.enable_example = false

RSpec::OpenAPI.post_process_hook = ->(_path, _records, spec) { OpenAPIDocs.post_process(spec) }
