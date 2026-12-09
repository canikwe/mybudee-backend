# Settings for the Swagger UI at /api-docs. See config/initializers/rswag.rb.
module ApiDocs
  # Production's docs are read-only: no "Try it out", so nobody changes real
  # data from the docs page by mistake. Staging and local stay interactive.
  def self.configure_ui(config)
    if AppEnv.production?
      config.config_object[:supportedSubmitMethods] = []
    else
      config.config_object.delete(:supportedSubmitMethods)
    end
  end
end
