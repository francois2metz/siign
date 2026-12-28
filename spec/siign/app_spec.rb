# frozen_string_literal: true

require 'rspec'
require 'rack/test'
require 'spec_helper'

require 'siign'

RSpec.describe Siign::App do
  include Rack::Test::Methods

  def app
    described_class
  end

  let(:db_path) { '/tmp/test.sqlite' }
  let(:tiime_password) { 'test' }
  let(:tiime_quote_folder) { '1111' }
  let(:webhook_secret) { 'h4ck3r' }
  let(:e_signature) { instance_double(Siign::ESignature) }

  before do
    FileUtils.rm db_path, force: true
    ENV['DB_PATH'] = db_path
    ENV['TIIME_PASSWORD'] = tiime_password
    ENV['E_SIGNATURE_WEBHOOK_SIGNATURE'] = webhook_secret
    ENV['TIIME_QUOTE_FOLDER'] = tiime_quote_folder
  end

  def expect_tiime_login
    expect(Siign::Tiime).to receive(:token)
    expect(Tiime::Company).to receive(:all).and_return([Tiime::Company.new(id: 42)])
  end

  describe 'GET /' do
    it 'returns a 200' do
      get '/'
      expect(last_response).to be_ok
      expect(last_response.status).to eq(200)
    end
  end

  describe 'GET /404' do
    it 'returns a 404' do
      get '/404'
      expect(last_response).not_to be_ok
      expect(last_response.status).to eq(404)
    end
  end

  describe 'GET /login' do
    it 'display the login form' do
      get '/login'
      expect(last_response).to be_ok
    end

    it 'redirect if logged' do
      post '/login', password: tiime_password

      get '/login'
      expect(last_response.status).to eq(302)
      expect(last_response.headers['location']).to eq('http://example.org/devis')
    end
  end

  describe 'POST /login' do
    it 'check the password and redirect to /devis' do
      post '/login', password: tiime_password

      expect(last_response.status).to eq(302)
      expect(last_response.headers['location']).to eq('http://example.org/devis')
    end

    it 'display the login form if the password is wrong' do
      post '/login', password: 'test2'

      expect(last_response.status).to eq(302)
      expect(last_response.headers['location']).to eq('http://example.org/login')
    end
  end

  describe 'GET /devis' do
    it 'display quotes when connected' do
      post '/login', password: tiime_password
      expect_tiime_login
      expect(Tiime::Quotation).to receive(:all).and_return([
                                                             Tiime::Quotation.new(title: 'Test Quotation'),
                                                             Tiime::Quotation.new(title: 'New Quotation')
                                                           ])

      get '/devis'
      expect(last_response).to be_ok
      expect(last_response.body).to match('Test Quotation')
      expect(last_response.body).to match('New Quotation')
    end

    it 'display nothing if not connected' do
      get '/devis'

      expect(last_response.status).to eq(302)
      expect(last_response.headers['location']).to eq('http://example.org/login')
    end
  end

  describe 'GET /devis/:id/end' do
    it 'display a message' do
      get '/devis/2/end'
      expect(last_response).to be_ok
    end
  end

  describe 'GET /devis/:id/:transactionid' do
    it 'display a quote' do
      Siign::Db.new(db_path).associate_quote_and_transaction('2', 'idsign')
      expect_tiime_login
      expect(Tiime::Quotation).to receive(:find).with(id: '2').and_return(Tiime::Quotation.new(title: 'Test Quotation'))
      expect(Siign::ESignature).to receive(:new).and_return(e_signature)
      expect(e_signature).to receive(:get_transaction)
        .with('idsign')
        .and_return(double(body: { 'result' => { 'signers' => { '1' => { 'signature_link' => 'link' } } } }))

      get '/devis/2/idsign'
      expect(last_response).to be_ok
      expect(last_response.body).to match('Test Quotation')
    end

    it 'returns a 404 when the esignture id doesnt exist' do
      expect(Siign::ESignature).to receive(:new).and_return(e_signature)
      expect(e_signature).to receive(:get_transaction).with('idsign').and_raise(Faraday::ResourceNotFound)

      get '/devis/2/idsign'
      expect(last_response).not_to be_ok
      expect(last_response.status).to eq(404)
    end
  end

  describe 'POST /webhook' do
    let(:quote_notification) { instance_double(Siign::QuoteNotification) }

    before do
      allow(Siign::QuoteNotification).to receive(:new).and_return(quote_notification)
    end

    [
      {
        event: 'request.completed',
        expected_quotation_status: 'accepted',
        expected_notification_status: :signed,
        expect_upload: true
      },
      {
        event: 'request.stopped',
        expected_quotation_status: nil,
        expected_notification_status: nil,
        expect_upload: false
      },
      {
        event: 'request.cancelled',
        expected_quotation_status: 'cancelled',
        expected_notification_status: :aborted,
        expect_upload: false
      },
      {
        event: 'request.deleted',
        expected_quotation_status: nil,
        expected_notification_status: nil,
        expect_upload: false
      },
      {
        event: 'request.expired',
        expected_quotation_status: 'cancelled',
        expected_notification_status: :expired,
        expect_upload: false
      },
      {
        event: 'request.declined',
        expected_quotation_status: 'refused',
        expected_notification_status: :refused,
        expect_upload: false
      },
      {
        event: 'signer.signed',
        expected_quotation_status: nil,
        expected_notification_status: nil,
        expect_upload: false
      },
      {
        event: 'signer.declined',
        expected_quotation_status: nil,
        expected_notification_status: nil,
        expect_upload: false
      },
      {
        event: 'signer.skipped',
        expected_quotation_status: nil,
        expected_notification_status: nil,
        expect_upload: false
      },
      {
        event: 'signer.expired',
        expected_quotation_status: nil,
        expected_notification_status: nil,
        expect_upload: false
      }
    ].each do |test|
      event = test[:event]
      expected_quotation = test[:expected_quotation_status]
      expected_notification = test[:expected_notification_status]

      it "for event: #{event}, update status: #{expected_quotation}, notification: #{expected_notification}" do
        Siign::Db.new(db_path).associate_quote_and_transaction('2', 'idsign')
        if expected_quotation.nil?
          expect(Tiime::Quotation).not_to receive(:find)
        else
          expect_tiime_login
          quotation = Tiime::Quotation.new(title: 'Test Quotation', status: 'saved', client_name: 'Awesome Client')
          expect(Tiime::Quotation).to receive(:find).with(id: '2').and_return(quotation)
          expect(quotation).to receive(:update)
          expect(quote_notification).to receive(:notify).with(expected_notification, 'Test Quotation', 'Awesome Client')
          if test[:expect_upload]
            expect(Tiime::Document).to receive(:create).with(category_id: tiime_quote_folder, file: instance_of(Siign::FakeFile))
          end
        end

        t = 42
        body = JSON.generate({ event: event, event_id: 'oneid', id_sign: 'idsign', pdf_file_base64: 'aGVsbG8=' })
        signature = OpenSSL::HMAC.hexdigest('SHA256', webhook_secret, "#{t}.#{body}")

        post "/webhook?secret=#{webhook_secret}",
             body,
             'CONTENT_TYPE' => 'application/json', 'HTTP_X_ESIG_SIGNATURE' => "t=#{t},v1=#{signature}"
        expect(last_response).to be_ok
        expect(quotation.status).to eql(expected_quotation) unless expected_quotation.nil?
      end
    end

    it 'returns a 403 when the signature doesnt exists' do
      post '/webhook',
           JSON.generate({ Id: 'idsign', Status: 5, Name: 'Test Quotation' }),
           'CONTENT_TYPE' => 'application/json'
      expect(last_response).not_to be_ok
      expect(last_response.status).to eq(403)
    end

    it 'returns a 403 when the signature dont match' do
      post '/webhook',
           JSON.generate({ Id: 'idsign', Status: 5, Name: 'Test Quotation' }),
           'CONTENT_TYPE' => 'application/json',
           'X-Esig-Signature' => 't=1797280187,v1=fd370b761260c91aa47e1d382e254510107e85d4f48c777c626d77e5a8112145'
      expect(last_response).not_to be_ok
      expect(last_response.status).to eq(403)
    end
  end

  describe 'POST /devis/:id' do
    it 'create the e_signature transaction when connected' do
      post '/login', password: tiime_password
      expect_tiime_login
      quote = Tiime::Quotation.new(title: 'Test Quotation',
                                   status: 'saved',
                                   lang_country_code: 'FR',
                                   client: Tiime::Quotation.new({ id: 1 }))
      customer = Tiime::Customer.new({ id: 1,
                                       email: 'francois@example.net',
                                       address: '2 avenue de l\'observatoire',
                                       address_complement: nil,
                                       city: 'Paris',
                                       postal_code: '75000',
                                       country: Tiime::Customer.new(name: 'France'),
                                       phone: '+33600000000' })
      contact = Tiime::Contact.new({ firstname: 'François',
                                     lastname: 'de Metz' })
      expect(Tiime::Quotation).to receive(:find)
        .with(id: '3')
        .and_return(quote)
      expect(Tiime::Quotation).to receive(:pdf).with(id: '3').and_return('pdftext')
      expect(Tiime::Customer).to receive(:find)
        .with(id: 1)
        .and_return(customer)
      expect(Tiime::Contact).to receive(:all).with(id: 1).and_return([contact])

      expect(Siign::ESignature).to receive(:new).and_return(e_signature)
      expect(e_signature).to receive(:create_transaction_from_quote)
        .with(
          quote,
          'pdftext',
          customer,
          contact,
          webhook: 'http://example.org/webhook',
          redirect: 'http://example.org/devis/3/end'
        ).and_return(double(body: { 'result' => { 'id_sign' => 'idsign' } }))
      post '/devis/3'

      expect(last_response.headers['location']).to eq('http://example.org/devis')
      expect(Siign::Db.new(db_path).get_transaction_by_quote_id('3')).to eq('idsign')
    end

    it 'disallow when the quote status is not saved' do
      post '/login', password: tiime_password
      expect_tiime_login
      expect(Tiime::Quotation).to receive(:find)
        .with(id: '3')
        .and_return(Tiime::Quotation.new(title: 'Test Quotation',
                                         status: 'accepted',
                                         client: Tiime::Quotation.new({ id: 1 })))
      post '/devis/3'

      expect(last_response).not_to be_ok
      expect(last_response.status).to eq(403)
    end
  end

  describe 'DELETE /devis/:id' do
    context 'when connected' do
      before do
        post '/login', password: tiime_password
      end

      it 'cancel the esignature transaction and remove the link in db' do
        Siign::Db.new(db_path).associate_quote_and_transaction('2', 'idsign')
        expect_tiime_login
        expect(Tiime::Quotation).to receive(:find)
          .with(id: '2')
          .and_return(Tiime::Quotation.new(title: 'Test Quotation',
                                           status: 'saved'))
        expect(Siign::ESignature).to receive(:new).and_return(e_signature)
        expect(e_signature).to receive(:cancel_transaction).with('idsign')

        delete '/devis/2'
        expect(last_response.status).to eq(302)
        expect(last_response.headers['location']).to eq('http://example.org/devis')

        expect(Siign::Db.new(db_path).get_transaction_by_quote_id('2')).to be_nil
      end

      it 'with method override cancel the esignature transaction and remove the link in db' do
        Siign::Db.new(db_path).associate_quote_and_transaction('2', 'idsign')
        expect_tiime_login
        expect(Tiime::Quotation).to receive(:find)
          .with(id: '2')
          .and_return(Tiime::Quotation.new(title: 'Test Quotation',
                                           status: 'saved'))
        expect(Siign::ESignature).to receive(:new).and_return(e_signature)
        expect(e_signature).to receive(:cancel_transaction).with('idsign')

        post '/devis/2', _method: 'delete'
        expect(last_response.status).to eq(302)
        expect(last_response.headers['location']).to eq('http://example.org/devis')

        expect(Siign::Db.new(db_path).get_transaction_by_quote_id('2')).to be_nil
      end

      it 'cannot when the quote is accepted' do
        Siign::Db.new(db_path).associate_quote_and_transaction('2', 'idsign')

        expect_tiime_login
        expect(Tiime::Quotation).to receive(:find)
          .with(id: '2')
          .and_return(Tiime::Quotation.new(title: 'Test Quotation',
                                           status: 'accepted'))

        delete '/devis/2'
        expect(last_response.status).to eq(403)
      end
    end

    context 'when disconnected' do
      it 'redirect to /login' do
        delete '/devis/1'

        expect(last_response.status).to eq(302)
        expect(last_response.headers['location']).to eq('http://example.org/login')
      end
    end
  end
end
