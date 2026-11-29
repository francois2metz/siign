# frozen_string_literal: true

require 'rspec'
require 'siign/docage'

RSpec.describe Siign::Docage do
  let(:faraday) { double }

  describe '#create_transaction_from_quote' do
    let(:quote) { Tiime::Quotation.new(title: 'name', lang_country_code: 'FR') }
    let(:customer) do
      Tiime::Customer.new({ id: 1,
                            email: 'francois@example.net',
                            address: '2 avenue de l\'observatoire',
                            address_complement: nil,
                            city: 'Paris',
                            postal_code: '75000',
                            country: Tiime::Customer.new(name: 'France'),
                            phone: '+33600000000' })
    end
    let(:contact) do
      Tiime::Contact.new({ firstname: 'François',
                           lastname: 'de Metz' })
    end

    it 'create a transaction' do
      allow(Faraday).to receive(:new).and_return(faraday)
      expect(faraday).to receive(:post).with(
        '/Transactions/CreateFullTransaction',
        {
          Transaction: {
            Name: 'name',
            IsTest: false,
            TransactionFiles: [
              {
                Filename: 'devis.pdf',
                FriendlyName: 'Devis'
              }
            ],
            TransactionMembers: [
              {
                NotifyInvitation: false,
                NotifySignature: false,
                NotifyRefusal: false,
                NotifyCompletion: false,
                FriendlyName: 'Client'
              }
            ],
            Webhook: 'https://example.net'
          },
          Client: {
            Email: 'francois@example.net',
            FirstName: 'François',
            LastName: 'de Metz',
            Address1: '2 avenue de l\'observatoire',
            Address2: nil,
            City: 'Paris',
            ZipCode: '75000',
            Country: 'France',
            Mobile: '+33600000000',
            Language: 1
          },
          Devis: be_a(Faraday::Multipart::FilePart)
        }
      )
      described_class.new('user', 'token').create_transaction_from_quote(
        quote,
        StringIO.new('file'),
        customer,
        contact,
        webhook: 'https://example.net'
      )
    end

    it 'create a transaction with contact detail' do
      allow(Faraday).to receive(:new).and_return(faraday)
      expect(faraday).to receive(:post).with(
        '/Transactions/CreateFullTransaction',
        {
          Transaction: {
            Name: 'name',
            IsTest: false,
            TransactionFiles: [
              {
                Filename: 'devis.pdf',
                FriendlyName: 'Devis'
              }
            ],
            TransactionMembers: [
              {
                NotifyInvitation: false,
                NotifySignature: false,
                NotifyRefusal: false,
                NotifyCompletion: false,
                FriendlyName: 'Client'
              }
            ],
            Webhook: 'https://example.net'
          },
          Client: {
            Email: 'francois-contact@example.net',
            FirstName: 'François',
            LastName: 'de Metz',
            Address1: '2 avenue de l\'observatoire',
            Address2: nil,
            City: 'Paris',
            ZipCode: '75000',
            Country: 'France',
            Mobile: 'phonenew',
            Language: 0
          },
          Devis: be_a(Faraday::Multipart::FilePart)
        }
      )
      described_class.new('user', 'token').create_transaction_from_quote(
        Tiime::Quotation.new(title: 'name', lang_country_code: 'GB'),
        StringIO.new('file'),
        customer,
        Tiime::Contact.new({ firstname: 'François',
                             lastname: 'de Metz',
                             email: 'francois-contact@example.net',
                             phone: 'phonenew' }),
        webhook: 'https://example.net'
      )
    end

    it 'create a transaction in test mode' do
      allow(Faraday).to receive(:new).and_return(faraday)
      expect(faraday).to receive(:post).with(
        '/Transactions/CreateFullTransaction',
        {
          Transaction: {
            Name: 'name',
            IsTest: true,
            TransactionFiles: [
              {
                Filename: 'devis.pdf',
                FriendlyName: 'Devis'
              }
            ],
            TransactionMembers: [
              {
                NotifyInvitation: false,
                NotifySignature: false,
                NotifyRefusal: false,
                NotifyCompletion: false,
                FriendlyName: 'Client'
              }
            ]
          },
          Client: {
            Email: 'francois@example.net',
            FirstName: 'François',
            LastName: 'de Metz',
            Address1: '2 avenue de l\'observatoire',
            Address2: nil,
            City: 'Paris',
            ZipCode: '75000',
            Country: 'France',
            Mobile: '+33600000000',
            Language: 1
          },
          Devis: be_a(Faraday::Multipart::FilePart)
        }
      )
      described_class.new('user', 'token', is_test: true).create_transaction_from_quote(
        quote,
        StringIO.new('file'),
        customer,
        contact
      )
    end
  end

  describe '#get_transaction' do
    it 'returns the transaction' do
      allow(Faraday).to receive(:new).and_return(faraday)
      expect(faraday).to receive(:get).with(
        '/Transactions/ById/iddocage'
      )

      described_class.new('user', 'token').get_transaction('iddocage')
    end
  end

  describe '#cancel_transaction' do
    it 'cancel the transaction' do
      allow(Faraday).to receive(:new).and_return(faraday)
      expect(faraday).to receive(:get).with(
        '/Transactions/Abort/iddocage'
      )

      described_class.new('user', 'token').cancel_transaction('iddocage')
    end
  end
end
