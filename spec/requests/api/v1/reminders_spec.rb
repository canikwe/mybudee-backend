require 'rails_helper'

# Characterization specs: they record how the reminders routes and the
# server's "due today" logic behave today, including known defects (tagged
# legacy_defect). See spec/README.md.
RSpec.describe 'Reminders API', type: :request do
  let(:user) { create(:user) }
  let(:contact) { create(:contact, user: user, first_name: 'Ada', last_name: 'Lovelace') }

  # The server works out "today" itself, so these load the profile on a fixed date.
  def profile_reminder_on(date, reminder)
    travel_to(date) { get '/api/v1/profile', headers: auth_headers(user) }
    json['reminders'].find { |r| r['id'] == reminder.id }
  end

  describe 'computed fields on a fixed date' do
    it 'RULE-001: match is true when a weekly reminder lands on today (interval 3, Nov 1 → Nov 22)' do
      reminder = create(:reminder, contact: contact, start_date: Date.new(2026, 11, 1), interval: 3, period: 'weekly')

      expect(profile_reminder_on(Date.new(2026, 11, 22), reminder)['match']).to be(true)
    end

    it 'RULE-001: match is false when a weekly reminder skips today (interval 2: Nov 1, 15, 29)' do
      reminder = create(:reminder, contact: contact, start_date: Date.new(2026, 11, 1), interval: 2, period: 'weekly')

      expect(profile_reminder_on(Date.new(2026, 11, 22), reminder)['match']).to be(false)
    end

    it 'RULE-001: match is true for a one-off reminder dated today and false for one dated yesterday' do
      today = create(:reminder, contact: contact, recurring: false, start_date: Date.new(2026, 11, 22), end_date: Date.new(2026, 11, 22))
      yesterday = create(:reminder, contact: contact, recurring: false, start_date: Date.new(2026, 11, 21), end_date: Date.new(2026, 11, 21))

      travel_to(Date.new(2026, 11, 22)) { get '/api/v1/profile', headers: auth_headers(user) }

      by_id = json['reminders'].index_by { |r| r['id'] }
      expect(by_id[today.id]['match']).to be(true)
      expect(by_id[yesterday.id]['match']).to be(false)
    end

    it 'RULE-001: match is false when the start date is in the future' do
      reminder = create(:reminder, contact: contact, start_date: Date.new(2026, 12, 1))

      expect(profile_reminder_on(Date.new(2026, 11, 22), reminder)['match']).to be(false)
    end

    it 'RULE-001: match is false once the end date has passed' do
      reminder = create(:reminder, contact: contact, start_date: Date.new(2026, 10, 1), end_date: Date.new(2026, 10, 31), period: 'daily')

      expect(profile_reminder_on(Date.new(2026, 11, 22), reminder)['match']).to be(false)
    end

    it 'expired is true after the end date and false on it; contact_name is the full name' do
      reminder = create(:reminder, contact: contact, end_date: Date.new(2026, 11, 22))

      expect(profile_reminder_on(Date.new(2026, 11, 22), reminder)).to include('expired' => false, 'contact_name' => 'Ada Lovelace')
      expect(profile_reminder_on(Date.new(2026, 11, 23), reminder)).to include('expired' => true)
    end
  end

  describe 'snooze' do
    it 'RULE-039: a snooze from an earlier day is cleared in the database when the reminder is next loaded' do
      reminder = create(:reminder, contact: contact, snoozed: true, current: Date.new(2026, 11, 21))

      profile_reminder_on(Date.new(2026, 11, 22), reminder)

      expect(reminder.reload.snoozed).to be(false)
    end

    it 'RULE-039: a snooze from today stays' do
      reminder = create(:reminder, contact: contact, snoozed: true, current: Date.new(2026, 11, 22))

      expect(profile_reminder_on(Date.new(2026, 11, 22), reminder)['snoozed']).to be(true)
      expect(reminder.reload.snoozed).to be(true)
    end

    it 'RULE-039: a snooze with no current date never resets' do
      reminder = create(:reminder, contact: contact, snoozed: true, current: nil)

      profile_reminder_on(Date.new(2026, 11, 22), reminder)

      expect(reminder.reload.snoozed).to be(true)
    end

    it 'RULE-038: snoozing saves snoozed and current as sent and responds 202' do
      reminder = create(:reminder, contact: contact)

      travel_to(Date.new(2026, 11, 22)) do
        patch "/api/v1/reminders/#{reminder.id}", params: { reminder: { snoozed: true, current: '2026-11-22' } },
                                                  headers: auth_headers(user), as: :json
      end

      expect(response).to have_http_status(:accepted)
      expect(json).to include('snoozed' => true, 'current' => '2026-11-22')
      expect(reminder.reload).to have_attributes(snoozed: true, current: Date.new(2026, 11, 22))
    end
  end

  describe 'POST /api/v1/reminders' do
    let(:params) do
      { reminder: { msg: 'call', start_date: '2026-11-22', end_date: '2026-12-31', period: 'weekly', interval: 1,
                    recurring: true, priority: 1, contact_id: contact.id } }
    end

    it 'RULE-018: responds 401 without a token' do
      post '/api/v1/reminders', params: params, as: :json

      expect(response).to have_http_status(:unauthorized)
      expect(json).to eq('message' => 'Please log in')
    end

    it 'RULE-026: creates the reminder and responds 202 with it, including its computed fields' do
      travel_to(Date.new(2026, 11, 22)) do
        expect { post '/api/v1/reminders', params: params, headers: auth_headers(user), as: :json }.to change(Reminder, :count).by(1)
      end

      expect(response).to have_http_status(:accepted)
      expect_shape(json, reminder_shape)
      expect(json).to include('msg' => 'call', 'contact_id' => contact.id, 'match' => true, 'expired' => false,
                              'contact_name' => 'Ada Lovelace')
    end

    it 'RULE-026: saves nothing and responds 422 with the errors when the contact is unknown' do
      expect do
        post '/api/v1/reminders', params: { reminder: params[:reminder].merge(contact_id: 0) }, headers: auth_headers(user), as: :json
      end.not_to change(Reminder, :count)

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to eq('message' => ['Contact must exist'])
    end

    # SEC-003 (#56)
    it "RULE-045: saves nothing and responds 422 \"Contact must exist\" for another user's contact" do
      theirs = create(:contact)

      expect do
        post '/api/v1/reminders', params: { reminder: params[:reminder].merge(contact_id: theirs.id) }, headers: auth_headers(user), as: :json
      end.not_to change(Reminder, :count)

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to eq('message' => ['Contact must exist'])
    end
  end

  describe 'PATCH /api/v1/reminders/:id' do
    let(:reminder) { create(:reminder, contact: contact, msg: 'call') }

    it 'RULE-018: responds 401 without a token' do
      patch "/api/v1/reminders/#{reminder.id}", params: { reminder: { msg: 'text' } }, as: :json

      expect(response).to have_http_status(:unauthorized)

      expect(json).to eq('message' => 'Please log in')
    end

    it 'updates the reminder and responds 202 with it' do
      travel_to(Date.new(2026, 11, 22)) do
        patch "/api/v1/reminders/#{reminder.id}", params: { reminder: { msg: 'text' } }, headers: auth_headers(user), as: :json
      end

      expect(response).to have_http_status(:accepted)
      expect_shape(json, reminder_shape)
      expect(json['msg']).to eq('text')
    end

    # The frontend's edit form sends the schedule as well as the message.
    it 'updates the schedule, priority and contact without a message' do
      other_contact = create(:contact, user: user)

      travel_to(Date.new(2026, 11, 22)) do
        patch "/api/v1/reminders/#{reminder.id}", params: {
          reminder: {
            start_date: '2026-12-01', end_date: '2027-06-01', interval: 2, period: 'monthly',
            recurring: true, priority: 3, contact_id: other_contact.id
          }
        }, headers: auth_headers(user), as: :json
      end

      expect(response).to have_http_status(:accepted)
      expect(reminder.reload).to have_attributes(
        msg: 'call', interval: 2, period: 'monthly', recurring: true, priority: 3, contact_id: other_contact.id
      )
      expect(reminder.start_date.to_date).to eq(Date.new(2026, 12, 1))
      expect(reminder.end_date.to_date).to eq(Date.new(2027, 6, 1))
    end

    # SEC-003 (#56)
    it "RULE-045: responds 404 to another user's reminder and changes nothing" do
      theirs = create(:reminder, msg: 'call')

      travel_to(Date.new(2026, 11, 22)) do
        patch "/api/v1/reminders/#{theirs.id}", params: { reminder: { msg: 'mine now' } }, headers: auth_headers(user), as: :json
      end

      expect(response).to have_http_status(:not_found)
      expect(json).to eq('message' => 'Not found')
      expect(theirs.reload.msg).to eq('call')
    end

    it "RULE-045: responds 422 \"Contact must exist\" when moved to another user's contact, and changes nothing" do
      reminder = create(:reminder, contact: contact)
      theirs = create(:contact)

      travel_to(Date.new(2026, 11, 22)) do
        patch "/api/v1/reminders/#{reminder.id}", params: { reminder: { contact_id: theirs.id } }, headers: auth_headers(user), as: :json
      end

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to eq('message' => ['Contact must exist'])
      expect(reminder.reload.contact_id).to eq(contact.id)
    end
  end

  # A recurring reminder needs a positive interval and a known period, or
  # Reminder#match never gets past the start date (#94).
  describe 'repeat settings' do
    let(:params) do
      { msg: 'call', start_date: '2026-11-22', end_date: '2026-12-31', period: 'weekly', interval: 1,
        recurring: true, priority: 1, contact_id: contact.id }
    end

    # A regression would hang the request, so fail it instead.
    def within_five_seconds(&block)
      Timeout.timeout(5, &block)
    end

    bad_settings = {
      'a missing interval' => [{ interval: nil }, ["Interval can't be blank"]],
      'an interval of 0' => [{ interval: 0 }, ['Interval must be greater than 0']],
      'a negative interval' => [{ interval: -1 }, ['Interval must be greater than 0']],
      'a missing period' => [{ period: nil }, ["Period can't be blank"]],
      'an unknown period' => [{ period: 'fortnightly' }, ['Period is not included in the list']]
    }

    bad_settings.each do |name, (changes, errors)|
      it "POST saves nothing and responds 422 with the errors for #{name}" do
        expect do
          post '/api/v1/reminders', params: { reminder: params.merge(changes) }, headers: auth_headers(user), as: :json
        end.not_to change(Reminder, :count)

        expect(response).to have_http_status(:unprocessable_content)
        expect(json).to eq('message' => errors)
      end

      it "PATCH saves nothing and responds 422 with the errors for #{name}" do
        reminder = create(:reminder, contact: contact, msg: 'call', interval: 2, period: 'monthly')

        patch "/api/v1/reminders/#{reminder.id}", params: { reminder: changes.merge(msg: 'text') },
                                                  headers: auth_headers(user), as: :json

        expect(response).to have_http_status(:unprocessable_content)
        expect(json).to eq('message' => errors)
        expect(reminder.reload).to have_attributes(msg: 'call', interval: 2, period: 'monthly')
      end
    end

    it 'saves a one-off reminder without an interval or period' do
      travel_to(Date.new(2026, 11, 22)) do
        post '/api/v1/reminders', params: { reminder: params.merge(recurring: false, interval: nil, period: nil) },
                                  headers: auth_headers(user), as: :json
      end

      expect(response).to have_http_status(:accepted)
      expect(json).to include('interval' => nil, 'period' => nil, 'match' => true)
    end

    describe 'a stored reminder saved before the checks' do
      let!(:reminder) do
        create(:reminder, contact: contact, start_date: Date.new(2026, 11, 1)).tap do |r|
          r.update_columns(interval: 0, period: 'fortnightly')
        end
      end

      it 'has match false on the profile instead of hanging' do
        within_five_seconds { profile_reminder_on(Date.new(2026, 11, 22), reminder) }

        expect(response).to have_http_status(:accepted)
        expect(json['reminders'].find { |r| r['id'] == reminder.id }['match']).to be(false)
      end

      it 'has match false at login instead of hanging' do
        travel_to(Date.new(2026, 11, 22)) do
          within_five_seconds do
            post '/api/v1/login', params: { user: { username: user.username, password: 'password-123' } }, as: :json
          end
        end

        expect(response).to have_http_status(:accepted)
        expect(json['reminders'].find { |r| r['id'] == reminder.id }['match']).to be(false)
      end

      it 'has match false for each bad setting', openapi: false do
        travel_to(Date.new(2026, 11, 22)) do
          [{ interval: nil }, { interval: 0 }, { interval: -1 }, { period: nil }, { period: 'fortnightly' }].each do |changes|
            reminder.update_columns(interval: 1, period: 'weekly', **changes)

            expect(within_five_seconds { reminder.reload.match }).to be(false)
          end
        end
      end

      it 'responds 422 to a PATCH that leaves the bad settings' do
        within_five_seconds do
          patch "/api/v1/reminders/#{reminder.id}", params: { reminder: { msg: 'text' } }, headers: auth_headers(user), as: :json
        end

        expect(response).to have_http_status(:unprocessable_content)
        expect(json).to eq('message' => ['Interval must be greater than 0', 'Period is not included in the list'])
      end

      it 'responds 202 to a PATCH that fixes them' do
        travel_to(Date.new(2026, 11, 22)) do
          within_five_seconds do
            patch "/api/v1/reminders/#{reminder.id}", params: { reminder: { interval: 3, period: 'weekly' } },
                                                      headers: auth_headers(user), as: :json
          end
        end

        expect(response).to have_http_status(:accepted)
        expect_shape(json, reminder_shape)
        expect(json).to include('interval' => 3, 'period' => 'weekly', 'match' => true)
      end
    end
  end

  describe 'dates' do
    let(:params) do
      { msg: 'call', start_date: '2026-11-22', end_date: '2026-12-31', period: 'weekly', interval: 1,
        recurring: true, priority: 1, contact_id: contact.id }
    end

    missing_dates = {
      'a start date' => [{ start_date: nil }, ["Start date can't be blank"]],
      'an end date' => [{ end_date: nil }, ["End date can't be blank"]]
    }

    missing_dates.each do |name, (changes, errors)|
      it "POST saves nothing and responds 422 with the errors without #{name}" do
        expect do
          post '/api/v1/reminders', params: { reminder: params.merge(changes) }, headers: auth_headers(user), as: :json
        end.not_to change(Reminder, :count)

        expect(response).to have_http_status(:unprocessable_content)
        expect(json).to eq('message' => errors)
      end

      it "PATCH changes nothing and responds 422 with the errors when #{name.sub(/^an? /, 'the ')} is removed" do
        reminder = create(:reminder, contact: contact, msg: 'call')

        patch "/api/v1/reminders/#{reminder.id}", params: { reminder: changes.merge(msg: 'text') },
                                                  headers: auth_headers(user), as: :json

        expect(response).to have_http_status(:unprocessable_content)
        expect(json).to eq('message' => errors)
        expect(reminder.reload).to have_attributes(msg: 'call', start_date: Date.new(2026, 11, 1), end_date: Date.new(2026, 12, 31))
      end
    end

    # Stored rows aren't what the API accepts, so they stay out of openapi.yaml.
    it 'has match and expired false on the profile for a stored reminder without dates', openapi: false do
      reminder = create(:reminder, contact: contact).tap { |r| r.update_columns(start_date: nil, end_date: nil) }

      shown = profile_reminder_on(Date.new(2026, 11, 22), reminder)

      expect(response).to have_http_status(:accepted)
      expect(shown).to include('match' => false, 'expired' => false)
    end
  end

  describe 'DELETE /api/v1/reminders/:id' do
    let!(:reminder) { create(:reminder, contact: contact) }

    it 'RULE-018: responds 401 without a token' do
      delete "/api/v1/reminders/#{reminder.id}"

      expect(response).to have_http_status(:unauthorized)

      expect(json).to eq('message' => 'Please log in')
    end

    it 'RULE-042: deletes the reminder, keeps its encounters with the old reminder_id and responds 202', :legacy_defect do
      encounters = create_list(:encounter, 2, contact: contact, reminder: reminder)

      travel_to(Date.new(2026, 11, 22)) do
        expect { delete "/api/v1/reminders/#{reminder.id}", headers: auth_headers(user) }.to change(Reminder, :count).by(-1)
      end

      expect(response).to have_http_status(:accepted)
      expect_shape(json, reminder_shape)
      expect(encounters.map { |e| e.reload.reminder_id }).to all(eq(reminder.id))
    end

    # SEC-003 (#56)
    it "RULE-045: responds 404 to another user's reminder and deletes nothing" do
      theirs = create(:reminder)

      travel_to(Date.new(2026, 11, 22)) do
        expect { delete "/api/v1/reminders/#{theirs.id}", headers: auth_headers(user) }.not_to change(Reminder, :count)
      end

      expect(response).to have_http_status(:not_found)
      expect(json).to eq('message' => 'Not found')
    end
  end
end
