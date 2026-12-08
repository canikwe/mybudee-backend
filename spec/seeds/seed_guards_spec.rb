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

  def run_in_rails_production
    allow(Rails).to receive(:env).and_return(ActiveSupport::StringInquirer.new('production'))
  end

  {
    'db/seeds.rb' => 'jojo',
    'spec/e2e/seed.rb' => 'e2e-robin'
  }.each do |name, seeded_username|
    describe name do
      let(:path) { Rails.root.join(name) }

      shared_examples 'refuses to seed' do
        it 'stops without changing any data' do
          create(:user)

          expect do
            expect { load path }.to raise_error(SystemExit)
          end.not_to change(User, :count)
        end
      end

      shared_examples 'seeds' do
        it 'seeds' do
          User.where(username: seeded_username).destroy_all

          silence_warnings { load path }

          expect(User.where(username: seeded_username)).to exist
        end
      end

      context 'when APP_ENV is production' do
        before { ENV['APP_ENV'] = 'production' }

        include_examples 'refuses to seed'
      end

      context 'when Rails runs in production and APP_ENV is unset' do
        before do
          run_in_rails_production
          ENV['APP_ENV'] = nil
        end

        include_examples 'refuses to seed'
      end

      context 'when Rails runs in production and APP_ENV is blank' do
        before do
          run_in_rails_production
          ENV['APP_ENV'] = ''
        end

        include_examples 'refuses to seed'
      end

      context 'when Rails runs in production and APP_ENV is staging' do
        before do
          run_in_rails_production
          ENV['APP_ENV'] = 'staging'
        end

        include_examples 'seeds'
      end

      context 'when APP_ENV is staging' do
        before { ENV['APP_ENV'] = 'staging' }

        include_examples 'seeds'
      end
    end
  end
end
