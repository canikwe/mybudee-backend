require 'rails_helper'

# Both seed scripts delete data before seeding, so they must refuse to run on
# production. See AppEnv.
RSpec.describe 'Seed scripts' do
  around do |example|
    original = ENV['APP_ENV']
    example.run
  ensure
    ENV['APP_ENV'] = original
  end

  {
    'db/seeds.rb' => 'jojo',
    'spec/e2e/seed.rb' => 'e2e-robin'
  }.each do |name, seeded_username|
    describe name do
      let(:path) { Rails.root.join(name) }

      context 'when APP_ENV is production' do
        before { ENV['APP_ENV'] = 'production' }

        it 'stops without changing any data' do
          create(:user)

          expect do
            expect { load path }.to raise_error(SystemExit)
          end.not_to change(User, :count)
        end
      end

      context 'when APP_ENV is staging' do
        before { ENV['APP_ENV'] = 'staging' }

        it 'seeds' do
          User.where(username: seeded_username).destroy_all

          silence_warnings { load path }

          expect(User.where(username: seeded_username)).to exist
        end
      end
    end
  end
end
