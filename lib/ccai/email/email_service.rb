# frozen_string_literal: true

# Copyright (c) 2025 CloudContactAI LLC
# Licensed under the MIT License. See LICENSE in the project root for license information.

require 'erb'
require 'faraday'
require 'json'

module CCAI
  module Email
    # Service for sending email campaigns through the CCAI API
    class EmailService
      # Create a new EmailService instance
      #
      # @param client [CCAI::Client] The parent CCAI client
      def initialize(client)
        @client = client
      end

      # Send an email campaign to one or more recipients
      #
      # @param accounts [Array<Hash>] List of recipient accounts with firstName, lastName, email
      # @param subject [String] Email subject
      # @param message [String] The HTML message content
      # @param sender_email [String] Sender's email address
      # @param reply_email [String] Reply-to email address
      # @param sender_name [String] Sender's name
      # @param title [String] Campaign title
      # @param options [CCAI::SMS::Options, nil] Optional settings
      # @return [Hash] API response
      def send(accounts, subject, message, sender_email, reply_email, sender_name, title = nil, options = nil)
        campaign_title = title || subject
        campaign = {
          subject: subject,
          title: campaign_title,
          message: message,
          senderEmail: sender_email,
          replyEmail: reply_email,
          senderName: sender_name,
          accounts: accounts.map { |a| a.is_a?(Hash) ? a : a.to_hash },
          campaignType: 'EMAIL',
          addToList: 'noList',
          contactInput: 'accounts',
          fromType: 'single',
          senders: []
        }

        send_campaign(campaign, options)
      end

      # Send one email to one existing contact, without creating a campaign.
      #
      # The subject and the message can include personalization tags such as ${firstName}. The message is HTML
      # and can't include an unsubscribe link. The sender, when given, must be one of the client's senders (see
      # {#get_senders}); without it the client's default sender is used. The sender name and the reply-to are the
      # sender's own unless given, for this email only.
      #
      # @param contact_id [String] The id of an existing contact
      # @param subject [String] Email subject
      # @param message [String] The HTML message content
      # @param sender_email [String, nil] Optional sender's email address
      # @param sender_name [String, nil] Optional sender's display name
      # @param reply_email [String, nil] Optional reply-to email address
      # @return [Hash] The email that was saved, queued as PENDING: messageId, campaignId, contactId, email,
      #   subject, senderEmail, senderName, replyEmail and status
      # @raise [ArgumentError] If the contact id, the subject or the message is empty
      # @raise [CCAI::Error] With "API Error: <status> - <body>" when the API refuses the request: 404 (unknown
      #   contact), 400 (no email address, unsubscribed, bounced, marked as spam, no email provider, unknown
      #   sender, unsubscribe link), 403 (untrusted account) or 423 (account locked from sending today)
      def send_to_contact(contact_id, subject, message, sender_email = nil, sender_name = nil, reply_email = nil)
        raise ArgumentError, 'Contact ID is required' if contact_id.nil? || contact_id.empty?
        raise ArgumentError, 'Subject is required' if subject.nil? || subject.empty?
        raise ArgumentError, 'Message content is required' if message.nil? || message.empty?

        payload = { subject: subject, message: message }
        payload[:senderEmail] = sender_email if sender_email && !sender_email.empty?
        payload[:senderName] = sender_name if sender_name && !sender_name.empty?
        payload[:replyEmail] = reply_email if reply_email && !reply_email.empty?

        custom_request('post', "/contacts/#{ERB::Util.url_encode(contact_id)}/send", payload)
      end

      # The senders the client can send single emails from, the default one first
      #
      # @return [Array<Hash>] Each sender: senderEmail, senderName, replyEmail and default; empty when the client
      #   has no email provider
      def get_senders
        custom_request('get', '/contacts/senders')
      end

      # Send a single email to one recipient
      #
      # @param first_name [String] Recipient's first name
      # @param last_name [String] Recipient's last name
      # @param email [String] Recipient's email address
      # @param subject [String] Email subject
      # @param message [String] The HTML message content
      # @param sender_email [String] Sender's email address
      # @param reply_email [String] Reply-to email address
      # @param sender_name [String] Sender's name
      # @param title [String] Campaign title
      # @param options [CCAI::SMS::Options, nil] Optional settings
      # @return [Hash] API response
      def send_single(first_name, last_name, email, subject, message, text_content = nil, sender_email = 'noreply@cloudcontactai.com', reply_email = 'noreply@cloudcontactai.com', sender_name = 'CloudContactAI', title = nil, options = nil, data: nil, custom_account_id: nil)
        account = {
          firstName: first_name,
          lastName: last_name,
          email: email,
          phone: ''
        }
        account[:customAccountId] = custom_account_id if custom_account_id
        account[:data] = data if data

        campaign = {
          subject: subject,
          title: title || subject,
          message: message,
          senderEmail: sender_email,
          replyEmail: reply_email,
          senderName: sender_name,
          accounts: [account],
          campaignType: 'EMAIL',
          addToList: 'noList',
          contactInput: 'accounts',
          fromType: 'single',
          senders: []
        }
        campaign[:textContent] = text_content if text_content

        send_campaign(campaign, options)
      end

      # Send an email campaign with full campaign hash
      #
      # @param campaign [Hash] The email campaign configuration
      # @param options [CCAI::SMS::Options, nil] Optional settings
      # @return [Hash] API response
      def send_campaign(campaign, options = nil)
        validate_campaign(campaign)

        options&.on_progress&.call('Preparing to send email campaign')

        begin
          options&.on_progress&.call('Sending email campaign')

          response = custom_request('post', '/campaigns', campaign)

          options&.on_progress&.call('Email campaign sent successfully')
          response
        rescue => e
          options&.on_progress&.call('Email campaign sending failed')
          raise e
        end
      end

      private

      # Make a custom API request to the email campaigns API
      #
      # @param method [String] HTTP method
      # @param endpoint [String] API endpoint
      # @param data [Hash, nil] Request data
      # @return [Hash] API response
      def custom_request(method, endpoint, data = nil)
        url = "#{@client.email_base_url}#{endpoint}"

        connection = Faraday.new do |conn|
          conn.headers['Authorization'] = "Bearer #{@client.api_key}"
          conn.headers['Content-Type'] = 'application/json'
          conn.headers['Accept'] = '*/*'
          conn.headers['AccountId'] = @client.client_id
          conn.headers['ClientId'] = @client.client_id
        end

        begin
          response = connection.run_request(method.to_sym, url, data ? data.to_json : nil, nil)

          if response.success?
            response.body.empty? ? {} : JSON.parse(response.body)
          else
            raise CCAI::Error.new("API Error: #{response.status} - #{response.body}")
          end
        rescue Faraday::Error => e
          raise CCAI::Error.new("Request failed: #{e.message}")
        end
      end

      # Validate email campaign configuration
      #
      # @param campaign [Hash] Campaign configuration
      # @raise [ArgumentError] If validation fails
      def validate_campaign(campaign)
        raise ArgumentError, 'At least one account is required' unless campaign[:accounts]&.is_a?(Array) && !campaign[:accounts].empty?
        raise ArgumentError, 'Subject is required' unless campaign[:subject]
        raise ArgumentError, 'Campaign title is required' unless campaign[:title]
        raise ArgumentError, 'Message content is required' unless campaign[:message]
        raise ArgumentError, 'Sender email is required' unless campaign[:senderEmail]
        raise ArgumentError, 'Reply email is required' unless campaign[:replyEmail]
        raise ArgumentError, 'Sender name is required' unless campaign[:senderName]

        campaign[:accounts].each_with_index do |account, index|
          raise ArgumentError, "First name is required for account at index #{index}" unless account[:firstName]
          raise ArgumentError, "Last name is required for account at index #{index}" unless account[:lastName]
          raise ArgumentError, "Email is required for account at index #{index}" unless account[:email]
        end
      end
    end
  end
end
