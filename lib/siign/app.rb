# frozen_string_literal: true

require 'securerandom'
require 'sinatra'
require 'tiime'

module Siign
  # The web app to serve requests
  class App < Sinatra::Base
    QUOTE_STATUS_TO_BOOTSTRAP = {
      'saved' => 'primary',
      'accepted' => 'success',
      'refused' => 'secondary',
      'cancelled' => 'secondary'
    }.freeze

    EVENT_TO_TIIME_STATUS = {
      'request.completed' => 'accepted',
      'request.cancelled' => 'cancelled',
      'request.expired' => 'cancelled',
      'request.declined' => 'refused'
    }.freeze

    EVENT_TO_NOTIFICATION = {
      'request.completed' => :signed,
      'request.cancelled' => :aborted,
      'request.expired' => :expired,
      'request.declined' => :refused
    }.freeze

    use Rack::MethodOverride
    enable :sessions
    set :session_secret, ENV.fetch('SESSION_SECRET') { SecureRandom.hex(64) }

    not_found do
      @title = 'Page non trouvée'

      erb :error404, layout: :default
    end

    get '/' do
      @title = 'Siign - Signature des devis Tiime électroniquement'

      erb :index, layout: :default
    end

    get '/login' do
      return redirect('/devis') if logged?

      @title = 'Connexion'

      erb :login, layout: :default
    end

    post '/login' do
      if ENV.fetch('TIIME_PASSWORD', nil) == params[:password]
        session[:logged] = true
        redirect to('/devis')
      else
        redirect to('/login')
      end
    end

    get '/devis' do
      return redirect('/login') unless logged?

      login_tiime

      @quotes = ::Tiime::Quotation.all
      @quotes_and_transactions = db.list_quotes_and_transactions
      @title = 'Devis'

      erb :quotes, layout: :default
    end

    get '/devis/:id/end' do
      @title = 'Merci'
      erb :end, layout: :base
    end

    get '/devis/:id/:transactionid' do
      transaction = e_signature.get_transaction(params[:transactionid])
      login_tiime
      quote = ::Tiime::Quotation.find(id: params[:id])

      @link = transaction.body['result']['signers']['1']['signature_link']
      @title = quote.title

      erb :quote, layout: :base
    rescue Faraday::ResourceNotFound
      halt 404
    end

    post '/webhook' do
      request.body.rewind
      body = request.body.read

      halt 403 unless e_signature_match?(body)

      data = JSON.parse body

      halt unless EVENT_TO_TIIME_STATUS.keys.include?(data['event'])

      quote = update_quote_status(data['id_sign'], data['event'])
      upload_quote_signed(quote, data) if data['event'] == 'request.completed'
      QuoteNotification.new.notify(EVENT_TO_NOTIFICATION[data['event']], quote.title, quote.client_name)
    rescue Faraday::ResourceNotFound
      halt 404
    end

    post '/devis/:id' do
      return redirect('/login') unless logged?

      Siign.logger.debug "Creating signature for #{params[:id]}"
      login_tiime

      quote_id = params[:id]
      quote = ::Tiime::Quotation.find(id: quote_id)

      halt 403 unless Tiime.can_create_transaction?(quote)

      quote_pdf = ::Tiime::Quotation.pdf(id: quote_id)
      customer = ::Tiime::Customer.find(id: quote.client.id)
      contacts = ::Tiime::Contact.all(id: quote.client.id)

      transaction = e_signature.create_transaction_from_quote(
        quote,
        quote_pdf,
        customer,
        contacts.first,
        webhook: url('/webhook'),
        redirect: url("/devis/#{params[:id]}/end")
      )

      db.associate_quote_and_transaction(quote_id, transaction.body['result']['id_sign'])

      redirect to('/devis')
    end

    delete '/devis/:id' do
      return redirect('/login') unless logged?

      login_tiime

      quote_id = params[:id]
      quote = ::Tiime::Quotation.find(id: quote_id)

      halt 403 unless Tiime.can_cancel_transaction?(quote)

      transaction_id = db.get_transaction_by_quote_id(params[:id])
      e_signature.cancel_transaction(transaction_id)

      db.remove_transaction(params[:id])

      redirect to('/devis')
    end

    private

    def e_signature
      @e_signature ||= ESignature.new(ENV.fetch('E_SIGNATURE_USER_ID', nil), ENV.fetch('E_SIGNATURE_API_KEY', nil))
    end

    def db
      @db ||= Db.new(ENV.fetch('DB_PATH', nil))
    end

    def login_tiime
      access_token = Tiime.token(ENV.fetch('TIIME_USER', nil), ENV.fetch('TIIME_PASSWORD', nil))
      ::Tiime.bearer = access_token
      company = ::Tiime::Company.all.first
      ::Tiime.default_company_id = company.id
    end

    def logged?
      session[:logged] == true
    end

    def e_signature_match?(body)
      return false if request.env['HTTP_X_ESIG_SIGNATURE'].nil?

      m = /t=(\d+),v1=([a-f0-9]{64})/.match(request.env['HTTP_X_ESIG_SIGNATURE'])
      signature = OpenSSL::HMAC.hexdigest('SHA256', ENV.fetch('E_SIGNATURE_WEBHOOK_SIGNATURE', nil),
                                          "#{m.match(1)}.#{body}")
      OpenSSL.secure_compare(signature, m.match(2))
    end

    def update_quote_status(transaction_id, status)
      quote_id = db.get_quote_by_transaction_id(transaction_id)
      login_tiime
      quote = ::Tiime::Quotation.find(id: quote_id)

      return quote unless EVENT_TO_TIIME_STATUS.keys.include?(status)

      quote.status = EVENT_TO_TIIME_STATUS[status]
      quote.update
      quote
    end

    def upload_quote_signed(quote, data)
      ::Tiime::Document.create(category_id: ENV.fetch('TIIME_QUOTE_FOLDER', nil),
                               file: Siign::FakeFile.new(
                                 Base64.strict_decode64(data['pdf_file_base64']), "devis-#{quote.number}-signed.pdf"
                               ))
    end
  end

  # Fake file to upload document to tiime
  class FakeFile < StringIO
    attr_reader :path

    def initialize(string, filename)
      super(string)
      @path = filename
    end
  end
end
