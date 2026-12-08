require 'rails_helper'

RSpec.describe AppEnv do
  around do |example|
    original = ENV['APP_ENV']
    example.run
  ensure
    ENV['APP_ENV'] = original
  end

  context 'when APP_ENV is set' do
    before { ENV['APP_ENV'] = 'staging' }

    it 'is APP_ENV' do
      expect(AppEnv.name).to eq('staging')
      expect(AppEnv.production?).to be(false)
    end
  end

  context 'when APP_ENV is unset or blank' do
    it 'is the Rails environment' do
      ['', nil].each do |value|
        ENV['APP_ENV'] = value

        expect(AppEnv.name).to eq('test')
      end
    end
  end

  context 'when APP_ENV is production' do
    before { ENV['APP_ENV'] = 'production' }

    it 'is production' do
      expect(AppEnv.production?).to be(true)
    end
  end
end
