source 'https://rubygems.org'
git_source(:github) { |repo| "https://github.com/#{repo}.git" }

ruby '3.4.13'

# Bundle edge Rails instead: gem 'rails', github: 'rails/rails'
gem 'rails', '~> 8.1.0'
# Use postgresql as the database for Active Record
gem 'pg', '>= 0.18', '< 2.0'
# Use Puma as the app server
gem 'puma', '~> 7.2'
# Build JSON APIs with ease. Read more: https://github.com/rails/jbuilder
# gem 'jbuilder', '~> 2.5'
# Use Redis adapter to run Action Cable in production
# gem 'redis', '~> 4.0'
# Use ActiveModel has_secure_password
gem 'bcrypt', '~> 3.1.7'
gem 'active_model_serializers'
gem 'jwt', '~> 2.10'
gem "factory_bot_rails"
gem 'dry-monads'

# Use ActiveStorage variant
# gem 'mini_magick', '~> 4.8'

# Use Capistrano for deployment
# gem 'capistrano-rails', group: :development

# Reduces boot times through caching; required in config/boot.rb
gem 'bootsnap', '>= 1.18.4', require: false

# Use Rack CORS for handling Cross-Origin Resource Sharing (CORS), making cross-origin AJAX possible
gem 'rack-cors'

gem 'verbs'

# Serve the OpenAPI file and Swagger UI at /api-docs
gem 'rswag-api', '~> 2.17'
gem 'rswag-ui', '~> 2.17'

group :development, :test do
  # Call 'byebug' anywhere in the code to stop execution and get a debugger console
  gem 'byebug', '~> 12.0', platforms: %i[mri windows]
  gem 'pry-byebug', '~> 3.11'
  gem 'faker'
  gem 'rspec-rails', '~> 8.1'
  gem 'bundler-audit', '~> 0.9', require: false
end

group :test do
  # Writes docs/api/openapi.yaml from the request specs when run with OPENAPI=1
  gem 'rspec-openapi', '~> 0.37', require: false
  gem 'simplecov', '~> 1.4', require: false
end

group :development do
  gem 'foreman'
  gem 'listen', '~> 3.5'
end


# Windows does not include zoneinfo files, so bundle the tzinfo-data gem
gem 'tzinfo-data', platforms: %i[windows jruby]
