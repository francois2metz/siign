# frozen_string_literal: true

require 'rspec'
require 'siign/e_signature'

RSpec.describe Siign::ESignature do
  let(:faraday) { double }

  describe '#create_transaction_from_quote' do
    let(:quote) { Tiime::Quotation.new(title: 'name', lang_country_code: 'FR') }
    let(:customer) do
      Tiime::Customer.new({ id: 1,
                            email: 'francois@example.net',
                            phone: '+33600000000' })
    end
    let(:contact) do
      Tiime::Contact.new({ firstname: 'François',
                           lastname: 'de Metz' })
    end

    it 'create a transaction' do
      allow(Faraday).to receive(:new).and_return(faraday)
      expect(faraday).to receive(:post).with(
        '/v3/signature/request',
        {
          title: 'name',
          lang: 'fr',
          methods: [
            'otp-email-non-qualified'
          ],
          signature_place: 'position_auto',
          reminder: 0,
          send_email: false,
          email_notification: false,
          external_reference: 42,
          callback_url: 'https://example.net',
          signature_redirect: 'https://example.net/end',
          signers: [
            {
              firstname: 'François',
              lastname: 'de Metz',
              email: 'francois@example.net',
              phone: '+33600000000'
            }
          ],
          pdf_file_base64: 'ZmlsZQ=='
        }
      )
      described_class.new('user', 'token').create_transaction_from_quote(
        quote,
        'file',
        customer,
        contact,
        webhook: 'https://example.net',
        redirect: 'https://example.net/end'
      )
    end

    it 'create a transaction with contact detail' do
      allow(Faraday).to receive(:new).and_return(faraday)
      expect(faraday).to receive(:post).with(
        '/v3/signature/request',
        {
          title: 'name',
          lang: 'en',
          methods: [
            'otp-email-non-qualified'
          ],
          signature_place: 'position_auto',
          reminder: 0,
          send_email: false,
          email_notification: false,
          external_reference: 42,
          callback_url: 'https://example.net',
          signers: [
            {
              firstname: 'François',
              lastname: 'de Metz',
              email: 'francoisnew@example.net',
              phone: 'phonenew'
            }
          ],
          pdf_file_base64: 'ZmlsZQ=='
        }
      )
      described_class.new('user', 'token').create_transaction_from_quote(
        Tiime::Quotation.new(title: 'name', lang_country_code: 'GB'),
        'file',
        customer,
        Tiime::Contact.new({ firstname: 'François',
                             lastname: 'de Metz',
                             email: 'francoisnew@example.net',
                             phone: 'phonenew' }),
        webhook: 'https://example.net'
      )
    end
  end

  describe '#get_transaction' do
    it 'returns the transaction' do
      allow(Faraday).to receive(:new).and_return(faraday)
      expect(faraday).to receive(:get).with(
        '/v3/signature/getRequest?id_sign=idsign'
      )

      described_class.new('user', 'token').get_transaction('idsign')
    end
  end

  describe '#cancel_transaction' do
    it 'cancel the transaction' do
      allow(Faraday).to receive(:new).and_return(faraday)
      expect(faraday).to receive(:delete).with(
        '/v3/signature/cancel?id_sign=idsign'
      )

      described_class.new('user', 'token').cancel_transaction('idsign')
    end
  end
end
