class Api::V1::ContactsController < ApplicationController
  before_action :get_contact, only: [:destroy, :update]

  def destroy
    contact = @contact
    @contact.destroy
    render json: contact, status: :accepted
  end

  def update
    @contact.update(contact_params)
    render json: @contact
  end

  def create
    contact = current_user.contacts.new(contact_params)
    if contact.save
      render json: contact
    else
      render json: {message: "Ooop, dat ain't it"}
    end
  end

  private
  def get_contact
    @contact = current_user.contacts.find_by(id: params[:id])
    render_not_found unless @contact
  end

  # The owner is always the current user, so user_id isn't accepted.
  def contact_params
    params.require(:contact).permit(:first_name, :last_name, :kind, :details)
  end
end
