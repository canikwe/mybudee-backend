require 'rails_helper'

# Characterization specs: they record how the users routes and the token check
# behave today, including known defects (tagged legacy_defect). See spec/README.md.
RSpec.describe 'Users API', type: :request do
  let(:user) { create(:user, avatar: 'https://example.com/a.png') }

  describe 'GET /api/v1/profile' do
    it 'RULE-018: responds 401 "Please log in" without a token' do
      get '/api/v1/profile'

      expect(response).to have_http_status(:unauthorized)
      expect(json).to eq('message' => 'Please log in')
    end

    it 'RULE-034, RULE-035: responds 202 with the user, their reminders and their contacts' do
      contact = create(:contact, user: user)
      create(:encounter, contact: contact)
      create(:reminder, contact: contact)

      travel_to(Date.new(2026, 11, 22)) { get '/api/v1/profile', headers: auth_headers(user) }

      expect(response).to have_http_status(:accepted)
      expect(json.keys).to contain_exactly('user', 'reminders', 'contacts')
      expect_shape(json['user'], user_shape)
      expect_shape(json['reminders'].first, reminder_shape)
      expect_shape(json['contacts'].first, contact_shape)
      expect_shape(json['contacts'].first['encounters'].first, encounter_shape)
    end

    it 'RULE-019: raises (a 500 in production) when the token is "null"', :legacy_defect do
      expect { get '/api/v1/profile', headers: { 'Authorization' => 'Bearer null' } }
        .to raise_error(JWT::DecodeError)
    end

    it 'RULE-019: raises (a 500 in production) when the token is tampered with', :legacy_defect do
      tampered = "#{token_for(user)}x"

      expect { get '/api/v1/profile', headers: { 'Authorization' => "Bearer #{tampered}" } }
        .to raise_error(JWT::DecodeError)
    end

    it 'RULE-019: raises RecordNotFound (a 404 in production) for a valid token of a deleted user', :legacy_defect do
      headers = auth_headers(user)
      user.destroy

      expect { get '/api/v1/profile', headers: headers }.to raise_error(ActiveRecord::RecordNotFound)
    end

    it 'RULE-046: accepts a token years after it was issued', :legacy_defect do
      user.update!(password: 'correct-horse-42')
      token = travel_to(Time.zone.local(2023, 3, 5)) do
        post '/api/v1/login', params: { user: { username: user.username, password: 'correct-horse-42' } }, as: :json
        json['token']
      end

      travel_to(Time.zone.local(2030, 1, 1)) do
        get '/api/v1/profile', headers: { 'Authorization' => "Bearer #{token}" }
      end

      expect(response).to have_http_status(:accepted)
    end
  end

  describe 'GET /api/v1/users' do
    it 'RULE-018: responds 401 without a token' do
      get '/api/v1/users'

      expect(response).to have_http_status(:unauthorized)
      expect(json).to eq('message' => 'Please log in')
    end

    it 'RULE-047: lists every user to any logged-in user', :legacy_defect do
      others = create_list(:user, 2)

      get '/api/v1/users', headers: auth_headers(user)

      expect(response).to have_http_status(:accepted)
      expect(json.map { |u| u['id'] }).to match_array(User.pluck(:id))
      expect(json.map { |u| u['id'] }).to include(user.id, *others.map(&:id))
      json.each { |u| expect_shape(u, user_shape) }
    end
  end

  describe 'GET /api/v1/users/:id' do
    it 'RULE-018: responds 401 without a token' do
      get "/api/v1/users/#{user.id}"

      expect(response).to have_http_status(:unauthorized)

      expect(json).to eq('message' => 'Please log in')
    end

    it 'returns the logged-in user whatever id is requested' do
      other = create(:user)

      get "/api/v1/users/#{other.id}", headers: auth_headers(user)

      expect(response).to have_http_status(:accepted)
      expect_shape(json, user_shape)
      expect(json['id']).to eq(user.id)
    end
  end

  describe 'PATCH /api/v1/users/:id' do
    it 'RULE-018: responds 401 without a token' do
      patch "/api/v1/users/#{user.id}", params: { user: { bio: 'x' } }, as: :json

      expect(response).to have_http_status(:unauthorized)

      expect(json).to eq('message' => 'Please log in')
    end

    it 'updates the logged-in user and responds 202 with a message and the user' do
      patch "/api/v1/users/#{user.id}", params: { user: { bio: 'New bio' } }, headers: auth_headers(user), as: :json

      expect(response).to have_http_status(:accepted)
      expect(json.keys).to contain_exactly('message', 'user')
      expect(json['message']).to eq('Your account has been updated!')
      expect_shape(json['user'], user_shape)
      expect(user.reload.bio).to eq('New bio')
    end

    # The frontend's profile form sends these fields, without bio when it's unchanged.
    it 'updates names, username, email and avatar without bio' do
      patch "/api/v1/users/#{user.id}", params: {
        user: { first_name: 'Ada', last_name: 'Lovelace', username: 'ada', email: 'ada@example.com', avatar: 'https://example.com/ada.png' }
      }, headers: auth_headers(user), as: :json

      expect(response).to have_http_status(:accepted)
      expect(user.reload).to have_attributes(
        first_name: 'Ada', last_name: 'Lovelace', username: 'ada', email: 'ada@example.com', avatar: 'https://example.com/ada.png'
      )
    end

    it 'updates the logged-in user even when another id is in the URL' do
      other = create(:user, bio: 'Untouched')

      patch "/api/v1/users/#{other.id}", params: { user: { bio: 'Changed' } }, headers: auth_headers(user), as: :json

      expect(user.reload.bio).to eq('Changed')
      expect(other.reload.bio).to eq('Untouched')
    end

    ['javascript:alert(1)', 'data:image/png;base64,AAAA', 'example.com/a.png', 'https://', 'https://user@', 'https://:443/a.png', 'https://a b.png'].each do |value|
      it "changes nothing and responds 422 when the avatar is #{value.inspect}" do
        expect do
          patch "/api/v1/users/#{user.id}", params: { user: { bio: 'New bio', avatar: value } }, headers: auth_headers(user), as: :json
        end.not_to(change { user.reload.attributes })

        expect(response).to have_http_status(:unprocessable_content)
        expect(json).to eq('message' => ['Avatar must be an http or https URL'])
      end
    end

    it 'accepts an http avatar and an empty one' do
      ['http://example.com/a.png', ''].each do |value|
        patch "/api/v1/users/#{user.id}", params: { user: { avatar: value } }, headers: auth_headers(user), as: :json

        expect(response).to have_http_status(:accepted)
        expect(user.reload.avatar).to eq(value)
      end
    end

    it 'still updates the rest of the account when a stored avatar is not a web URL' do
      user.update_columns(avatar: 'javascript:alert(1)')

      patch "/api/v1/users/#{user.id}", params: { user: { bio: 'New bio' } }, headers: auth_headers(user), as: :json

      expect(response).to have_http_status(:accepted)
      expect(user.reload.bio).to eq('New bio')
    end
  end

  describe 'POST /api/v1/users' do
    let(:sign_up) do
      { first_name: 'Sam', last_name: 'Lee', username: 'samlee', email: 'sam@example.com', password: 'secret-1' }
    end

    def sign_up_with(attrs)
      post '/api/v1/users', params: { user: attrs }, as: :json
    end

    it 'RULE-020, RULE-022: signs up without a token and responds 202 with the user, empty lists and a token' do
      sign_up_with(sign_up)

      expect(response).to have_http_status(:accepted)
      expect(json.keys).to contain_exactly('message', 'user', 'reminders', 'contacts', 'token', 'authenticated')
      expect(json['message']).to eq('Thanks for signing up! Allow us to log you in 😬')
      expect_shape(json['user'], user_shape)
      expect(json['reminders']).to eq([])
      expect(json['contacts']).to eq([])
      expect(json['token']).to be_a(String).and be_present
      expect(json['authenticated']).to be(true)
    end

    it 'RULE-022, RULE-023: responds 406 "Password can\'t be blank" with no password' do
      sign_up_with(sign_up.except(:password))

      expect(response).to have_http_status(:not_acceptable)
      expect(json).to eq('message' => ["Password can't be blank"])
    end

    it 'RULE-023: responds 406 "Password can\'t be blank" for an empty password' do
      sign_up_with(sign_up.merge(password: ''))

      expect(response).to have_http_status(:not_acceptable)
      expect(json).to eq('message' => ["Password can't be blank"])
    end

    it 'responds 406 and creates no user when the avatar is not an http or https URL' do
      expect { sign_up_with(sign_up.merge(avatar: 'javascript:alert(1)')) }.not_to change(User, :count)

      expect(response).to have_http_status(:not_acceptable)
      expect(json).to eq('message' => ['Avatar must be an http or https URL'])
    end

    it 'RULE-023: accepts a one-character password' do
      sign_up_with(sign_up.merge(password: 'a'))

      expect(response).to have_http_status(:accepted)
    end

    it 'RULE-023: accepts a 72-byte password' do
      sign_up_with(sign_up.merge(password: 'a' * 72))

      expect(response).to have_http_status(:accepted)
    end

    it 'RULE-023: records the result for a 73-byte password' do
      sign_up_with(sign_up.merge(password: 'a' * 73))

      expect(response).to have_http_status(:not_acceptable)
      expect(json).to eq('message' => ['Password is too long'])
    end

    %w[password_confirm requestor_id requested_id].each do |key|
      it "RULE-022: raises (a 500 in production) when the body includes #{key}", :legacy_defect do
        expect { sign_up_with(sign_up.merge(key => '1')) }.to raise_error(ActiveModel::UnknownAttributeError)
      end
    end

    it 'RULE-024: rejects a username that is already taken' do
      create(:user, username: 'samlee')

      sign_up_with(sign_up)

      expect(response).to have_http_status(:not_acceptable)
      expect(json).to eq('message' => ['Username has already been taken'])
    end

    it 'RULE-024: rejects an email that is already taken' do
      create(:user, email: 'sam@example.com')

      sign_up_with(sign_up)

      expect(response).to have_http_status(:not_acceptable)
      expect(json).to eq('message' => ['Email has already been taken'])
    end

    it 'RULE-024: accepts a username and email that differ only in case' do
      create(:user, username: 'samlee', email: 'sam@example.com')

      sign_up_with(sign_up.merge(username: 'SamLee', email: 'Sam@Example.com'))

      expect(response).to have_http_status(:accepted)
    end

    it 'RULE-024: allows several users with no username or email' do
      create(:user, username: nil, email: nil)

      sign_up_with(sign_up.merge(username: nil, email: nil))

      expect(response).to have_http_status(:accepted)
    end
  end
end
