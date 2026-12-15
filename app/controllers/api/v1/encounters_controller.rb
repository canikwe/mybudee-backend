class Api::V1::EncountersController < ApplicationController
    before_action :get_encounter, only: [:destroy]

  def create
    encounter = Encounter.new(encounter_params.except(:contact_id))
    encounter.contact = own_contact(encounter_params[:contact_id])
    # 'call'.verb.conjugate :subject => 'Matz', tense: :past, aspect: :perfective
    encounter.verb = encounter.verb.verb.conjugate tense: :past, aspect: :perfective if encounter.verb.present?

    if encounter.save
      render json: encounter, status: :created
    else
      render json: { message: encounter.errors.full_messages }, status: :unprocessable_content
    end
  end

  def destroy
    encounter = @encounter
    @encounter.destroy
    render json: encounter, status: :accepted
  end

  private
  def encounter_params
    params.require(:encounter).permit(:contact_id, :reminder_id, :verb, :details, :rating, :date)
  end

  def get_encounter
    @encounter = current_user.encounters.find_by(id: params[:id])
    render_not_found unless @encounter
  end
end
