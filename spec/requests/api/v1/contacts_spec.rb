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

    it 'RULE-025: creates the contact and responds 200 with it' do
      expect do
        post '/api/v1/contacts',
             params: { contact: { first_name: 'Bo', last_name: 'Diddley', kind: 'Friend', details: 'Met at work', user_id: user.id } },
             headers: auth_headers(user), as: :json
      end.to change(Contact, :count).by(1)

      expect(response).to have_http_status(:ok)
      expect_shape(json, contact_shape)
      expect(json).to include('name' => 'Bo Diddley', 'friend_id' => user.id, 'kind' => 'Friend', 'encounters' => [])
    end

    it 'RULE-025: ignores fields that are not columns, such as avatar' do
      post '/api/v1/contacts',
           params: { contact: { first_name: 'Bo', user_id: user.id, avatar: 'https://example.com/a.png' } },
           headers: auth_headers(user), as: :json

      expect(response).to have_http_status(:ok)
      expect(json).not_to have_key('avatar')
    end

    it 'RULE-025: saves nothing and still responds 200 with a message when user_id is unknown', :legacy_defect do
      expect do
        post '/api/v1/contacts', params: { contact: { first_name: 'Bo', user_id: 0 } }, headers: auth_headers(user), as: :json
      end.not_to change(Contact, :count)

      expect(response).to have_http_status(:ok)
      expect(json).to eq('message' => "Ooop, dat ain't it")
    end

    it 'RULE-025, RULE-045: creates a contact for whichever user_id the client sends', :legacy_defect do
      other = create(:user)

      post '/api/v1/contacts', params: { contact: { first_name: 'Bo', user_id: other.id } }, headers: auth_headers(user), as: :json

      expect(response).to have_http_status(:ok)
      expect(json['friend_id']).to eq(other.id)
    end
  end

  describe 'PATCH /api/v1/contacts/:id' do
    let(:contact) { create(:contact, user: user, first_name: 'Bo') }

    it 'RULE-018: responds 401 without a token' do
      patch "/api/v1/contacts/#{contact.id}", params: { contact: { first_name: 'Al' } }, as: :json

      expect(response).to have_http_status(:unauthorized)

      expect(json).to eq('message' => 'Please log in')
    end

    it 'updates the contact and responds 200 with it' do
      patch "/api/v1/contacts/#{contact.id}", params: { contact: { first_name: 'Al' } }, headers: auth_headers(user), as: :json

      expect(response).to have_http_status(:ok)
      expect_shape(json, contact_shape)
      expect(json['first_name']).to eq('Al')
      expect(contact.reload.first_name).to eq('Al')
    end

    # The frontend's edit form sends these fields; any of them can be sent alone.
    it 'updates last_name, kind and details without first_name' do
      patch "/api/v1/contacts/#{contact.id}", params: { contact: { last_name: 'Diddley', kind: 'Family', details: 'Guitarist' } },
                                              headers: auth_headers(user), as: :json

      expect(response).to have_http_status(:ok)
      expect(contact.reload).to have_attributes(first_name: 'Bo', last_name: 'Diddley', kind: 'Family', details: 'Guitarist')
    end

    it "RULE-045: updates another user's contact", :legacy_defect do
      theirs = create(:contact, first_name: 'Theirs')

      patch "/api/v1/contacts/#{theirs.id}", params: { contact: { first_name: 'Mine now' } }, headers: auth_headers(user), as: :json

      expect(response).to have_http_status(:ok)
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
