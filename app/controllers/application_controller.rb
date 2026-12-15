class ApplicationController < ActionController::API
  include Api::V1::Authenticatable
  
  before_action :authorized

  def logged_in?
    !!current_user
  end

  def authorized
    render json: {message: 'Please log in'}, status: :unauthorized unless logged_in?
  end

  private

  # Another user's record answers the same as one that doesn't exist.
  def render_not_found
    render json: { message: 'Not found' }, status: :not_found
  end

  # The current user's contact with this id, or nil. A reminder or encounter
  # that names another user's contact then fails "Contact must exist", as it
  # does for a contact that doesn't exist.
  def own_contact(id)
    current_user.contacts.find_by(id: id)
  end

  def current_user
    if decoded_token
      user_id = decoded_token['user_id']
      @user = User.find(user_id)
    end
  end

  def decoded_token
    if auth_header
      token = auth_header.split(' ')[1]
      decode(token)
    end
  end

  def auth_header
    request.headers[:Authorization]
  end
end
