# Which deploy this is: development, test, staging or production. Every
# Heroku app runs RAILS_ENV=production, so deploys are told apart by APP_ENV,
# falling back to the Rails environment when it isn't set.
module AppEnv
  def self.name
    ENV['APP_ENV'].presence || Rails.env
  end

  def self.production?
    name == 'production'
  end
end
