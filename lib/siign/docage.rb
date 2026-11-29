# frozen_string_literal: true

require 'faraday'
require 'faraday/multipart'

module Siign
  # Make API request to Docage
  class Docage
    DOCAGE_STATUS_TO_SYMBOL = {
      0 => :draft,
      1 => :scheduled,
      2 => :waitinginformations,
      3 => :active,
      4 => :validated,
      5 => :signed,
      6 => :expired,
      7 => :refused,
      8 => :aborted
    }.freeze

    TIIME_LANG_TO_DOCAGE = {
      GB: 0,
      FR: 1,
      ES: 2,
      DE: 3,
      IT: 10,
      PT: 14
    }.freeze

    def initialize(username, api_key, is_test: false)
      @username = username
      @api_key = api_key
      @is_test = is_test
    end

    def create_transaction_from_quote(quote, fileio, customer, contact, webhook: nil)
      conn.post(
        '/Transactions/CreateFullTransaction',
        transaction_payload(quote.title, fileio, client_payload(customer, contact, quote.lang_country_code),
                            webhook: webhook)
      )
    end

    def get_transaction(id)
      conn.get("/Transactions/ById/#{id}")
    end

    def cancel_transaction(id)
      conn.get("/Transactions/Abort/#{id}")
    end

    def client_payload(customer, contact, lang)
      {
        Email: contact.email || customer.email,
        FirstName: contact.firstname,
        LastName: contact.lastname,
        Address1: customer.address,
        Address2: customer.address_complement,
        City: customer.city,
        ZipCode: customer.postal_code,
        Country: customer.country.name,
        Mobile: contact.phone || customer.phone,
        Language: TIIME_LANG_TO_DOCAGE[lang.to_sym]
      }
    end

    private

    def conn
      @conn ||= Faraday.new(url: 'https://api.docage.com') do |f|
        f.request :multipart
        f.response :raise_error
        f.response :json
        f.adapter :net_http
        f.request :authorization, :basic, @username, @api_key
      end
    end

    def transaction_payload(name, fileio, client, webhook:)
      {
        Transaction: {
          Name: name,
          IsTest: @is_test,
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
        }.tap { |t| t[:Webhook] = webhook unless webhook.nil? },
        Client: client,
        Devis: Faraday::Multipart::FilePart.new(fileio, 'application/pdf')
      }
    end
  end
end
