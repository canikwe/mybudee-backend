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
    config.load_defaults 7.0

    # Rails 7.1 default: don't add autoloaded paths to $LOAD_PATH.
    # Removed when load_defaults moves to 7.1.
    config.add_autoload_paths_to_load_path = false

    # Rails 7.1 default: drop the X-Download-Options header, which only Internet Explorer
    # used. Set here because new_framework_defaults_7_1.rb loads too late to change
    # response headers. Removed when load_defaults moves to 7.1.
    config.action_dispatch.default_headers.delete("X-Download-Options")

    # Write cache entries in the Rails 7.1 format. Rails 7.0 can't read them.
    # Removed when load_defaults moves to 7.1.
    config.active_support.cache_format_version = 7.1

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
