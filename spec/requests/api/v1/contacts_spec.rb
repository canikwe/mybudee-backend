require 'rails_helper'

# Characterization specs: they record how the contacts routes behave today,
# including known defects (tagged legacy_defect). See spec/README.md.
RSpec.describe 'Contacts API', type: :request do
  let(:user) { create(:user) }

  describe 'POST /api/v1/contacts' do
    it 'RULE-018: responds 401 without a token' do
      post '/api/v1/contacts', params: { contact: { first_name: 'Bo', user_id: user.id } }, as: :json

      expect(response).to have_http_status(:unauthorized)
      expect(json).to eq('message' => 'Please log in')
    end

    # `render json: ContactSerializer.new(contact)` fails under
    # active_model_serializers 0.10.14 (in the lockfile since 2023-11-30), so a
    # successful create saves the contact and then errors while rendering.
    it 'RULE-025: saves the contact, then raises while rendering it (a 500 in production)', :legacy_defect do
      expect do
        post '/api/v1/contacts',
             params: { contact: { first_name: 'Bo', last_name: 'Diddley', kind: 'Friend', user_id: user.id } },
             headers: auth_headers(user), as: :json
      end.to raise_error(NoMethodError, /model_name/).and change(Contact, :count).by(1)

      expect(Contact.last).to have_attributes(first_name: 'Bo', last_name: 'Diddley', kind: 'Friend', user_id: user.id)
    end

    it 'RULE-025: ignores fields that are not columns, such as avatar', :legacy_defect do
      expect do
        post '/api/v1/contacts',
             params: { contact: { first_name: 'Bo', user_id: user.id, avatar: 'https://example.com/a.png' } },
             headers: auth_headers(user), as: :json
      end.to raise_error(NoMethodError, /model_name/).and change(Contact, :count).by(1)
    end

    it 'RULE-025: saves nothing and still responds 200 with a message when user_id is unknown', :legacy_defect do
      expect do
        post '/api/v1/contacts', params: { contact: { first_name: 'Bo', user_id: 0 } }, headers: auth_headers(user), as: :json
      end.not_to change(Contact, :count)

      expect(response).to have_http_status(:ok)
      expect(json).to eq('message' => "Ooop, dat ain't it")
    end

    it 'RULE-025, RULE-045: saves a contact for whichever user_id the client sends', :legacy_defect do
      other = create(:user)

      expect do
        post '/api/v1/contacts', params: { contact: { first_name: 'Bo', user_id: other.id } }, headers: auth_headers(user), as: :json
      end.to raise_error(NoMethodError, /model_name/)

      expect(Contact.last.user_id).to eq(other.id)
    end
  end

  describe 'PATCH /api/v1/contacts/:id' do
    let(:contact) { create(:contact, user: user, first_name: 'Bo') }

    it 'RULE-018: responds 401 without a token' do
      patch "/api/v1/contacts/#{contact.id}", params: { contact: { first_name: 'Al' } }, as: :json

      expect(response).to have_http_status(:unauthorized)

      expect(json).to eq('message' => 'Please log in')
    end

    it 'saves the change, then raises while rendering the contact (a 500 in production)', :legacy_defect do
      expect do
        patch "/api/v1/contacts/#{contact.id}", params: { contact: { first_name: 'Al' } }, headers: auth_headers(user), as: :json
      end.to raise_error(NoMethodError, /model_name/)

      expect(contact.reload.first_name).to eq('Al')
    end

    it "RULE-045: updates another user's contact", :legacy_defect do
      theirs = create(:contact, first_name: 'Theirs')

      expect do
        patch "/api/v1/contacts/#{theirs.id}", params: { contact: { first_name: 'Mine now' } }, headers: auth_headers(user), as: :json
      end.to raise_error(NoMethodError, /model_name/)

      expect(theirs.reload.first_name).to eq('Mine now')
    end
  end

  describe 'DELETE /api/v1/contacts/:id' do
    let!(:contact) { create(:contact, user: user) }

    it 'RULE-018: responds 401 without a token' do
      delete "/api/v1/contacts/#{contact.id}"

      expect(response).to have_http_status(:unauthorized)

      expect(json).to eq('message' => 'Please log in')
    end

    it 'RULE-041: deletes the contact with its reminders and encounters and responds 202 with the contact' do
      reminders = create_list(:reminder, 2, contact: contact)
      create_list(:encounter, 2, contact: contact, reminder: reminders.first)
      create_list(:encounter, 2, contact: contact)

      expect { delete "/api/v1/contacts/#{contact.id}", headers: auth_headers(user) }
        .to change(Contact, :count).by(-1)
        .and change(Reminder, :count).by(-2)
        .and change(Encounter, :count).by(-4)

      expect(response).to have_http_status(:accepted)
      expect_shape(json, contact_shape)
      expect(json['id']).to eq(contact.id)
    end

    it "RULE-045: deletes another user's contact", :legacy_defect do
      theirs = create(:contact)

      expect { delete "/api/v1/contacts/#{theirs.id}", headers: auth_headers(user) }.to change(Contact, :count).by(-1)
      expect(response).to have_http_status(:accepted)
    end
  end
end
