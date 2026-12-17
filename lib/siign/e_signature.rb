# frozen_string_literal: true

require 'faraday'
require 'base64'

module Siign
  # Make API request to e-signature
  class ESignature
    TIIME_LANG_TO_ESIGNATURE = {
      GB: 'en',
      FR: 'fr',
      ES: 'es',
      DE: 'de',
      IT: 'en',
      PT: 'en'
    }.freeze

    def initialize(user_id, api_key)
      @user_id = user_id
      @api_key = api_key
    end

    def create_transaction_from_quote(quote, file, customer, contact, webhook: nil, redirect: nil)
      conn.post(
        '/v3/signature/request',
        transaction_payload(quote, file, signer_payload(customer, contact), webhook: webhook, redirect: redirect)
      )
    end

    def get_transaction(id)
      conn.get("/v3/signature/getRequest?id_sign=#{id}")
    end

    def cancel_transaction(id)
      conn.delete("/v3/signature/cancel?id_sign=#{id}")
    end

    private

    def conn
      @conn ||= Faraday.new(url: 'https://api.e-signature.eu') do |f|
        f.response :raise_error
        f.request :json
        f.response :json
        f.adapter :net_http
        f.headers['x-api-key'] = @api_key
        f.params['userid'] = @user_id
      end
    end

    def transaction_payload(quote, file, signer, webhook:, redirect:)
      {
        title: quote.title,
        lang: TIIME_LANG_TO_ESIGNATURE[quote.lang_country_code.to_sym],
        methods: [
          'otp-email-non-qualified'
        ],
        signature_place: 'position_auto',
        reminder: 0,
        send_email: false,
        email_notification: false,
        external_reference: 42,
        signers: [signer],
        pdf_file_base64: Base64.strict_encode64(file)
      }.tap do |t|
        t[:callback_url] = webhook unless webhook.nil?
        t[:signature_redirect] = redirect unless redirect.nil?
      end
    end

    def signer_payload(customer, contact)
      {
        firstname: contact.firstname,
        lastname: contact.lastname,
        email: contact.email || customer.email,
        phone: contact.phone || customer.phone
      }
    end
  end
end
