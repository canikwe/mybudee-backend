# Serves the API docs at /api-docs: Swagger UI, and the OpenAPI file that
# the request specs generate (see spec/support/openapi.rb).
Rswag::Api.configure do |c|
  c.openapi_root = Rails.root.join('docs', 'api').to_s
end

Rswag::Ui.configure do |c|
  c.openapi_endpoint '/api-docs/openapi.yaml', 'myBudee API v1'
end

# Runs after boot so ApiDocs and AppEnv can be autoloaded.
Rails.application.config.after_initialize do
  ApiDocs.configure_ui(Rswag::Ui.config)
end
