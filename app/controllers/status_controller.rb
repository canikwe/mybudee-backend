class StatusController < ApplicationController
  skip_before_action :authorized

  def show
    database_up = database_reachable?

    render json: {
      status: database_up ? 'ok' : 'error',
      environment: ENV.fetch('APP_ENV') { Rails.env },
      commit: ENV.fetch('HEROKU_SLUG_COMMIT', 'unknown'),
      database: database_up ? 'up' : 'down'
    }, status: database_up ? :ok : :service_unavailable
  end

  private

  def database_reachable?
    ActiveRecord::Base.connection.execute('SELECT 1')
    true
  rescue ActiveRecord::ActiveRecordError, PG::Error
    false
  end
end
