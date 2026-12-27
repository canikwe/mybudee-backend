# Browsers may call the API only from the sites listed in CORS_ALLOWED_ORIGINS,
# comma-separated, such as "https://staging--my-budee.netlify.app". Outside
# production, any localhost port is allowed too, for local frontends and the
# E2E image. The list is read on each request, so specs can change it.
module CorsOrigins
  LOCAL = %r{\Ahttp://(localhost|127\.0\.0\.1)(:\d+)?\z}

  def self.listed
    ENV.fetch('CORS_ALLOWED_ORIGINS', '').split(',').map(&:strip).reject(&:empty?)
  end

  def self.allowed?(origin)
    listed.include?(origin) || (!Rails.env.production? && LOCAL.match?(origin))
  end
end

raise 'CORS_ALLOWED_ORIGINS is not set' if Rails.env.production? && CorsOrigins.listed.empty?

# Rack::Cors answers preflights itself, so it has to come after the HTTPS
# redirect (ActionDispatch::SSL), and before the error pages so they get CORS
# headers too. The executor sits between the two.
Rails.application.config.middleware.insert_before ActionDispatch::Executor, Rack::Cors do
  allow do
    origins { |source, _env| CorsOrigins.allowed?(source) }

    resource '*',
      headers: :any,
      methods: [:get, :post, :put, :patch, :delete, :options, :head]
  end
end
