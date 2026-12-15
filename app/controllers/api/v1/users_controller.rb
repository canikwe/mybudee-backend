class Api::V1::UsersController < ApplicationController
  skip_before_action :authorized, only: [:create]

  def profile
    render json: {
      user: UserSerializer.new(@user),
      reminders: @user.reminders.map { |r| ReminderSerializer.new(r) },
      contacts: @user.contacts.map { |c| ContactSerializer.new(c) },
    }, status: :accepted
end

  def index
    render json: User.all, status: :accepted
  end

  def show
    render json: @user, status: :accepted
  end

  def update
    if @user.update(user_params)
      render json: {
        message: 'Your account has been updated!',
        user: UserSerializer.new(@user)
      }, status: :accepted
    else
      render json: { message: @user.errors.full_messages }, status: :unprocessable_content
    end
  end

  def create
    user = User.new(user_params)
    if user.save
      render json: {
        message: 'Thanks for signing up! Allow us to log you in 😬',
        user: UserSerializer.new(user),
        reminders: user.reminders.map { |r| ReminderSerializer.new(r) },
        contacts: user.contacts.map { |c| ContactSerializer.new(c) },
        token: encode({user_id: user.id}),
        authenticated: true
      }, status: :accepted
    else
      render json: {
        message: user.errors.full_messages
      }, status: :not_acceptable
    end
  end

  private

  def user_params
    params.require(:user).permit(:id, :first_name, :last_name, :username, :email, :avatar, :bio, :requestor_id, :requested_id, :password, :password_confirm)
  end

  def contact_params
    params.permit(:id, :requestor_id, :kind, :details)
  end
end
