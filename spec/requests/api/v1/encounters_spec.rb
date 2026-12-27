require 'rails_helper'

# Characterization specs: they record how the encounters routes behave today,
# including known defects (tagged legacy_defect). See spec/README.md.
RSpec.describe 'Encounters API', type: :request do
  let(:user) { create(:user) }
  let(:contact) { create(:contact, user: user) }
  let(:params) { { encounter: { contact_id: contact.id, verb: 'call', details: 'Caught up', rating: 4, date: '2026-11-22' } } }

  describe 'POST /api/v1/encounters' do
    it 'RULE-027: creates the encounter with the verb in the past tense and responds 201' do
      post '/api/v1/encounters', params: params, headers: auth_headers(user), as: :json

      expect(response).to have_http_status(:created)
      expect_shape(json, encounter_shape)
      expect(json).to include('verb' => 'called', 'contact_id' => contact.id, 'rating' => 4, 'date' => '2026-11-22')
    end

    # SEC-001 (#56)
    it 'RULE-020: responds 401 without a token and saves nothing' do
      expect { post '/api/v1/encounters', params: params, as: :json }.not_to change(Encounter, :count)

      expect(response).to have_http_status(:unauthorized)
      expect(json).to eq('message' => 'Please log in')
    end

    it "RULE-045: saves nothing and responds 422 \"Contact must exist\" for another user's contact" do
      theirs = create(:contact)

      expect do
        post '/api/v1/encounters', params: { encounter: params[:encounter].merge(contact_id: theirs.id) }, headers: auth_headers(user), as: :json
      end.not_to change(Encounter, :count)

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to eq('message' => ['Contact must exist'])
    end

    it 'RULE-043: links the encounter to the reminder it was logged from' do
      reminder = create(:reminder, contact: contact)

      post '/api/v1/encounters', params: { encounter: params[:encounter].merge(reminder_id: reminder.id) },
                                 headers: auth_headers(user), as: :json

      expect(response).to have_http_status(:created)
      expect(json['reminder_id']).to eq(reminder.id)
    end

    it 'RULE-027: responds 422 "Contact must exist" when the contact is unknown' do
      post '/api/v1/encounters', params: { encounter: params[:encounter].merge(contact_id: 0) }, headers: auth_headers(user), as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to eq('message' => ['Contact must exist'])
    end

    # SEC-013 (#58)
    it 'RULE-027: saves nothing and responds 422 "Reminder must exist" when the reminder_id matches no reminder' do
      expect do
        post '/api/v1/encounters', params: { encounter: params[:encounter].merge(reminder_id: 0) }, headers: auth_headers(user), as: :json
      end.not_to change(Encounter, :count)

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to eq('message' => ['Reminder must exist'])
    end

    it "RULE-045: saves nothing and responds 422 \"Reminder must exist\" for another user's reminder" do
      theirs = create(:reminder)

      expect do
        post '/api/v1/encounters', params: { encounter: params[:encounter].merge(reminder_id: theirs.id) }, headers: auth_headers(user), as: :json
      end.not_to change(Encounter, :count)

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to eq('message' => ['Reminder must exist'])
    end

    # SEC-013 (#58)
    it 'RULE-027: saves nothing and responds 422 "Verb can\'t be blank" when the verb is missing' do
      expect do
        post '/api/v1/encounters', params: { encounter: params[:encounter].except(:verb) }, headers: auth_headers(user), as: :json
      end.not_to change(Encounter, :count)

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to eq('message' => ["Verb can't be blank"])
    end

    # SEC-013 (#58)
    it 'RULE-027: saves nothing and responds 422 "Verb can\'t be blank" when the verb is empty' do
      expect do
        post '/api/v1/encounters', params: { encounter: params[:encounter].merge(verb: '') }, headers: auth_headers(user), as: :json
      end.not_to change(Encounter, :count)

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to eq('message' => ["Verb can't be blank"])
    end
  end

  describe 'DELETE /api/v1/encounters/:id' do
    let!(:encounter) { create(:encounter, contact: contact) }

    it 'deletes the encounter and responds 202 with it' do
      expect { delete "/api/v1/encounters/#{encounter.id}", headers: auth_headers(user) }.to change(Encounter, :count).by(-1)

      expect(response).to have_http_status(:accepted)
      expect_shape(json, encounter_shape)
      expect(json['id']).to eq(encounter.id)
    end

    # SEC-001 (#56)
    it 'RULE-020: responds 401 without a token and deletes nothing' do
      expect { delete "/api/v1/encounters/#{encounter.id}" }.not_to change(Encounter, :count)

      expect(response).to have_http_status(:unauthorized)
      expect(json).to eq('message' => 'Please log in')
    end

    it "RULE-045: responds 404 to another user's encounter and deletes nothing" do
      theirs = create(:encounter)

      expect { delete "/api/v1/encounters/#{theirs.id}", headers: auth_headers(user) }.not_to change(Encounter, :count)

      expect(response).to have_http_status(:not_found)
      expect(json).to eq('message' => 'Not found')
    end
  end
end
