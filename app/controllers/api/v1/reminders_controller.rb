class Api::V1::RemindersController < ApplicationController
  before_action :get_reminder, only: [:update, :destroy]

  def create
    reminder = Reminder.new(reminder_attributes)
    if reminder.save
      render json: reminder, status: :accepted
    else
      render json: { message: reminder.errors.full_messages }, status: :unprocessable_content
    end
  end
  
  def update
    # @reminder.advance_reminder
    if @reminder.update(reminder_attributes)
      render json: @reminder, status: :accepted
    else
      render json: { message: @reminder.errors.full_messages }, status: :unprocessable_content
    end
  end

  def destroy
    reminder = @reminder
    @reminder.destroy
    render json: reminder, status: :accepted
  end

  private
  def reminder_params
    params.require(:reminder).permit(:msg, :start_date, :interval, :period, :snoozed, :current, :contact_id, :recurring, :end_date, :priority)
  end

  # contact_id is looked up among the current user's contacts.
  def reminder_attributes
    attributes = reminder_params
    return attributes unless attributes.key?(:contact_id)

    attributes.except(:contact_id).merge(contact: own_contact(attributes[:contact_id]))
  end

  def get_reminder
    @reminder = current_user.reminders.find_by(id: params[:id])
    render_not_found unless @reminder
  end

end
