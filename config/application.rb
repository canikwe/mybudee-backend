require_relative "boot"

require "rails"
# Pick the frameworks you want:
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
require "active_storage/engine"
require "action_controller/railtie"
require "action_mailer/railtie"
require "action_mailbox/engine"
require "action_text/engine"
require "action_view/railtie"
require "action_cable/engine"
# require "sprockets/railtie"
require "rails/test_unit/railtie"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module MyNetworkBackend
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 6.1

    # Rails 7.0 default: turn off the legacy XSS filter in browsers. Set here because
    # new_framework_defaults_7_0.rb loads too late to change response headers.
    # Removed when load_defaults moves to 7.0.
    config.action_dispatch.default_headers["X-XSS-Protection"] = "0"

    # Rails 7.0 default: request.content_type returns the whole Content-Type header. Set
    # here because new_framework_defaults_7_0.rb loads too late to change requests.
    # Removed when load_defaults moves to 7.0.
    config.action_dispatch.return_only_request_media_type_on_content_type = false

    # Write cache entries in the Rails 7.0 format. Rails 6.1 can't read them.
    # Removed when load_defaults moves to 7.0.
    config.active_support.cache_format_version = 7.0

    # Stop Rails overriding #to_s on Date, Time, Numeric and ranges.
    # Removed when load_defaults moves to 7.0.
    config.active_support.disable_to_s_conversion = true

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.time_zone = "Central Time (US & Canada)"
    # config.eager_load_paths << Rails.root.join("extras")

    # Only loads a smaller set of middleware suitable for API only apps.
    # Middleware like session, flash, cookies can be added back manually.
    # Skip views, helpers and assets when generating a new resource.
    config.api_only = true
  end
end
