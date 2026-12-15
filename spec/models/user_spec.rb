require 'rails_helper'

RSpec.describe User do
  # No route sets splash_image, so it's checked here.
  describe 'splash_image' do
    let(:user) { create(:user) }

    it 'must be an http or https URL with a host' do
      ['javascript:alert(1)', 'https://user@'].each do |value|
        user.splash_image = value

        expect(user).not_to be_valid
        expect(user.errors.full_messages).to eq(['Splash image must be an http or https URL'])
      end
    end

    it 'can be an https URL or blank' do
      expect(user.tap { |u| u.splash_image = 'https://example.com/s.png' }).to be_valid
      expect(user.tap { |u| u.splash_image = '' }).to be_valid
    end
  end
end
