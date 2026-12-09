# frozen_string_literal: true

# Copyright (c) 2025 CloudContactAI LLC
# Licensed under the MIT License. See LICENSE in the project root for license information.

require 'erb'
require 'ccai/sms/models'

module CCAI
  module SMS
    # SMS service for sending messages through the CCAI API
    class SMSService
      # Create a new SMS service instance
      #
      # @param client [CCAI::Client] The parent CCAI client
      def initialize(client)
        @client = client
      end

      # Send an SMS message to one or more recipients
      #
      # @param accounts [Array<CCAI::SMS::Account>] List of recipient accounts
      # @param message [String] Message content (can include ${firstName} and ${lastName} variables)
      # @param title [String] Campaign title
      # @param sender_phone [String, nil] Optional sender phone number override
      # @param options [CCAI::SMS::Options, nil] Optional settings for the SMS send operation
      # @return [CCAI::SMS::Response] API response
      # @raise [ArgumentError] If required parameters are missing or invalid
      def send(accounts, message, title, sender_phone = nil, options = nil, template_id = nil)
        # Validate inputs
        raise ArgumentError, 'At least one account is required' if accounts.nil? || accounts.empty?
        raise ArgumentError, 'Message is required' if (message.nil? || message.empty?) && template_id.nil?
        raise ArgumentError, 'Title is required' if title.nil? || title.empty?

        # Create options if not provided
        options ||= Options.new

        # Notify progress if callback provided
        options.notify_progress('Preparing to send SMS')

        # Prepare the endpoint and data
        endpoint = "/clients/#{@client.client_id}/campaigns/direct"

        # Convert Account objects to hashes for API compatibility
        accounts_data = accounts.map(&:to_hash)

        campaign_data = {
          accounts: accounts_data,
          message: message,
          title: title
        }
        campaign_data[:senderPhone] = sender_phone if sender_phone
        campaign_data[:templateId] = template_id if template_id

        begin
          # Notify progress if callback provided
          options.notify_progress('Sending SMS')

          # Make the API request
          response_data = @client.request(:post, endpoint, campaign_data)

          # Notify progress if callback provided
          options.notify_progress('SMS sent successfully')

          # Convert response to Response object
          Response.new(response_data)
        rescue => e
          # Notify progress if callback provided
          options.notify_progress('SMS sending failed')

          raise e
        end
      end

      # Send a single SMS message to one recipient
      #
      # @param first_name [String] Recipient's first name
      # @param last_name [String] Recipient's last name
      # @param phone [String] Recipient's phone number (E.164 format)
      # @param message [String] Message content (can include ${firstName} and ${lastName} variables)
      # @param title [String] Campaign title
      # @param custom_data [String, nil] Optional custom data forwarded to webhook (sent as messageData)
      # @param sender_phone [String, nil] Optional sender phone number override
      # @param options [CCAI::SMS::Options, nil] Optional settings for the SMS send operation
      # @return [CCAI::SMS::Response] API response
      def send_single(first_name, last_name, phone, message, title, custom_data = nil, sender_phone = nil, options = nil)
        account = Account.new(
          first_name: first_name,
          last_name: last_name,
          phone: phone,
          custom_data: custom_data
        )

        send([account], message, title, sender_phone, options)
      end

      # Send one SMS (or MMS, with a picture file key) to one existing contact, without creating a campaign.
      #
      # The message goes out from the number the contact already texts with, so the conversation continues
      # there. The contact id is the one the contact endpoints return (a contact's userClientId also works).
      #
      # @param contact_id [String] The id of an existing contact
      # @param message [String] Message content (can include ${firstName} and ${lastName} variables)
      # @param picture_file_key [String, nil] Optional file key of an uploaded image, to send an MMS
      # @return [CCAI::SMS::Response] The message that was sent, queued as PENDING (not delivered yet)
      # @raise [ArgumentError] If the contact id or the message is empty
      # @raise [CCAI::Error] With "API Error: <status> - <body>" when the API refuses the request: 404 (unknown
      #   contact), 400 (no phone number, do-not-text, untrusted account) or 426 (plan limit)
      def send_to_contact(contact_id, message, picture_file_key = nil)
        raise ArgumentError, 'Contact ID is required' if contact_id.nil? || contact_id.empty?
        raise ArgumentError, 'Message is required' if message.nil? || message.empty?

        payload = { message: message }
        payload[:pictureFileKey] = picture_file_key if picture_file_key && !picture_file_key.empty?

        response_data = @client.request(:post, "/v2/messages/contact/#{ERB::Util.url_encode(contact_id)}/send", payload)
        Response.new(response_data)
      end

      # Send SMS using a pre-approved template (for template-controlled accounts).
      # The message body is resolved server-side from the template.
      #
      # @param accounts [Array<CCAI::SMS::Account>] List of recipient accounts
      # @param template_id [Integer] ID of the approved template
      # @param title [String] Campaign title
      # @param sender_phone [String, nil] Optional sender phone number
      # @param options [CCAI::SMS::Options, nil] Optional settings
      # @return [CCAI::SMS::Response] API response
      def send_with_template(accounts, template_id, title, sender_phone = nil, options = nil)
        send(accounts, '', title, sender_phone, options, template_id)
      end

      # Send SMS to a single recipient using a pre-approved template.
      #
      # @param first_name [String] Recipient's first name
      # @param last_name [String] Recipient's last name
      # @param phone [String] Recipient's phone number in E.164 format
      # @param template_id [Integer] ID of the approved template
      # @param title [String] Campaign title
      # @param sender_phone [String, nil] Optional sender phone number
      # @param options [CCAI::SMS::Options, nil] Optional settings
      # @return [CCAI::SMS::Response] API response
      def send_single_with_template(first_name, last_name, phone, template_id, title, sender_phone = nil, options = nil)
        account = Account.new(first_name: first_name, last_name: last_name, phone: phone)
        send_with_template([account], template_id, title, sender_phone, options)
      end

    end
  end
end
