# frozen_string_literal: true

# Copyright (c) 2025 CloudContactAI LLC
# Licensed under the MIT License. See LICENSE in the project root for license information.

require 'test_helper'

class TestSMSService < Minitest::Test
  def setup
    @client_id = 'test-client-id'
    @api_key = 'test-api-key'
    @client = CCAI.new(client_id: @client_id, api_key: @api_key)
    
    @account = CCAI::SMS::Account.new(
      first_name: 'John',
      last_name: 'Doe',
      phone: '+15551234567'
    )
    
    @message = 'Hello ${firstName}, this is a test message!'
    @title = 'Test Campaign'
  end

  def test_send_with_valid_inputs
    stub_request(:post, "#{@client.base_url}/clients/#{@client_id}/campaigns/direct")
      .with(
        body: {
          accounts: [
            {
              firstName: 'John',
              lastName: 'Doe',
              phone: '+15551234567'
            }
          ],
          message: @message,
          title: @title
        }.to_json,
        headers: {
          'Authorization' => "Bearer #{@api_key}",
          'Content-Type' => 'application/json',
          'Accept' => '*/*'
        }
      )
      .to_return(
        status: 200,
        body: {
          id: 'msg-123',
          status: 'sent',
          campaignId: 'camp-456',
          messagesSent: 1,
          timestamp: '2025-06-06T12:00:00Z'
        }.to_json,
        headers: { 'Content-Type' => 'application/json' }
      )
    
    response = @client.sms.send([@account], @message, @title)
    
    assert_equal 'msg-123', response.id
    assert_equal 'sent', response.status
    assert_equal 'camp-456', response.campaign_id
    assert_equal 1, response.messages_sent
    assert_equal '2025-06-06T12:00:00Z', response.timestamp
  end

  def test_send_with_empty_accounts
    assert_raises ArgumentError do
      @client.sms.send([], @message, @title)
    end
  end

  def test_send_with_empty_message
    assert_raises ArgumentError do
      @client.sms.send([@account], '', @title)
    end
  end

  def test_send_with_empty_title
    assert_raises ArgumentError do
      @client.sms.send([@account], @message, '')
    end
  end

  def test_send_with_progress_tracking
    stub_request(:post, "#{@client.base_url}/clients/#{@client_id}/campaigns/direct")
      .to_return(
        status: 200,
        body: { id: 'msg-123', status: 'sent' }.to_json,
        headers: { 'Content-Type' => 'application/json' }
      )
    
    progress_updates = []
    options = CCAI::SMS::Options.new(
      on_progress: ->(status) { progress_updates << status }
    )
    
    @client.sms.send([@account], @message, @title, nil, options)

    assert_equal 3, progress_updates.size
    assert_equal 'Preparing to send SMS', progress_updates[0]
    assert_equal 'Sending SMS', progress_updates[1]
    assert_equal 'SMS sent successfully', progress_updates[2]
  end

  def test_send_with_api_error
    stub_request(:post, "#{@client.base_url}/clients/#{@client_id}/campaigns/direct")
      .to_return(
        status: 400,
        body: { error: 'Bad request' }.to_json,
        headers: { 'Content-Type' => 'application/json' }
      )
    
    progress_updates = []
    options = CCAI::SMS::Options.new(
      on_progress: ->(status) { progress_updates << status }
    )
    
    assert_raises CCAI::Error do
      @client.sms.send([@account], @message, @title, nil, options)
    end

    assert_equal 3, progress_updates.size
    assert_equal 'Preparing to send SMS', progress_updates[0]
    assert_equal 'Sending SMS', progress_updates[1]
    assert_equal 'SMS sending failed', progress_updates[2]
  end

  def test_send_with_custom_fields_and_custom_data
    stub_request(:post, "#{@client.base_url}/clients/#{@client_id}/campaigns/direct")
      .with(
        body: hash_including(
          accounts: [hash_including(
            firstName: 'John',
            lastName: 'Doe',
            phone: '+15551234567',
            data: { city: 'Miami', country: 'USA', plan: 'premium' },
            messageData: '{"source":"ruby-sdk-test"}'
          )]
        )
      )
      .to_return(
        status: 200,
        body: {
          id: 'msg-cf-123',
          status: 'sent',
          message: 'SMS sent successfully',
          responseId: 'resp-abc-456'
        }.to_json,
        headers: { 'Content-Type' => 'application/json' }
      )

    account = CCAI::SMS::Account.new(
      first_name: 'John',
      last_name: 'Doe',
      phone: '+15551234567',
      data: { city: 'Miami', country: 'USA', plan: 'premium' },
      custom_data: '{"source":"ruby-sdk-test"}'
    )

    response = @client.sms.send([account], 'Hello ${firstName} from ${city}!', 'Test data field')

    assert_equal 'msg-cf-123', response.id
    assert_equal 'SMS sent successfully', response.message
    assert_equal 'resp-abc-456', response.response_id
  end

  def test_response_message_and_response_id
    stub_request(:post, "#{@client.base_url}/clients/#{@client_id}/campaigns/direct")
      .to_return(
        status: 200,
        body: {
          id: 'msg-123',
          status: 'sent',
          message: 'SMS sent successfully',
          responseId: 'resp-id-xyz'
        }.to_json,
        headers: { 'Content-Type' => 'application/json' }
      )

    response = @client.sms.send([@account], @message, @title)

    assert_equal 'SMS sent successfully', response.message
    assert_equal 'resp-id-xyz', response.response_id
  end

  def test_send_single
    stub_request(:post, "#{@client.base_url}/clients/#{@client_id}/campaigns/direct")
      .with(
        body: {
          accounts: [
            {
              firstName: 'Jane',
              lastName: 'Smith',
              phone: '+15559876543'
            }
          ],
          message: 'Hi ${firstName}, thanks for your interest!',
          title: 'Single Message Test'
        }.to_json
      )
      .to_return(
        status: 200,
        body: { id: 'msg-123', status: 'sent' }.to_json,
        headers: { 'Content-Type' => 'application/json' }
      )

    response = @client.sms.send_single(
      'Jane',
      'Smith',
      '+15559876543',
      'Hi ${firstName}, thanks for your interest!',
      'Single Message Test'
    )

    assert_equal 'msg-123', response.id
    assert_equal 'sent', response.status
  end

  def test_send_with_template
    stub_request(:post, "#{@client.base_url}/clients/#{@client_id}/campaigns/direct")
      .with(body: hash_including(templateId: 12345, message: '', title: 'Template Campaign'))
      .to_return(
        status: 200,
        body: { id: 'msg-tpl-1', status: 'sent', campaignId: 'camp-tpl-1' }.to_json,
        headers: { 'Content-Type' => 'application/json' }
      )

    response = @client.sms.send_with_template([@account], 12345, 'Template Campaign')

    assert_equal 'msg-tpl-1', response.id
    assert_equal 'sent', response.status
  end

  def test_send_single_with_template
    stub_request(:post, "#{@client.base_url}/clients/#{@client_id}/campaigns/direct")
      .with(body: hash_including(templateId: 99, title: 'Single Template'))
      .to_return(
        status: 200,
        body: { id: 'msg-tpl-2', status: 'sent' }.to_json,
        headers: { 'Content-Type' => 'application/json' }
      )

    response = @client.sms.send_single_with_template('Jane', 'Smith', '+15559876543', 99, 'Single Template')

    assert_equal 'msg-tpl-2', response.id
  end

  def test_send_to_contact
    stub_request(:post, "#{@client.base_url}/v2/messages/contact/c7f1/send")
      .with(
        body: { message: 'Hi Jane' }.to_json,
        headers: { 'Authorization' => "Bearer #{@api_key}", 'Content-Type' => 'application/json' }
      )
      .to_return(
        status: 200,
        body: { id: 98231, status: 'PENDING', message: 'Hi Jane', segments: 1 }.to_json,
        headers: { 'Content-Type' => 'application/json' }
      )

    response = @client.sms.send_to_contact('c7f1', 'Hi Jane')

    assert_equal 98231, response.id
    assert_equal 'PENDING', response.status
    assert_equal 'Hi Jane', response.message
    assert_equal 1, response[:segments]
    assert_requested :post, "#{@client.base_url}/v2/messages/contact/c7f1/send", times: 1
  end

  def test_send_to_contact_with_picture_sends_an_mms
    stub = stub_request(:post, "#{@client.base_url}/v2/messages/contact/c7f1/send")
      .with(body: { message: 'Look', pictureFileKey: 'clients/1/cat.png' }.to_json)
      .to_return(status: 200, body: { id: 1, status: 'PENDING' }.to_json, headers: { 'Content-Type' => 'application/json' })

    @client.sms.send_to_contact('c7f1', 'Look', 'clients/1/cat.png')

    assert_requested stub
  end

  def test_send_to_contact_encodes_the_contact_id
    stub = stub_request(:post, "#{@client.base_url}/v2/messages/contact/a%20b%2Fc/send")
      .to_return(status: 200, body: { id: 1 }.to_json, headers: { 'Content-Type' => 'application/json' })

    @client.sms.send_to_contact('a b/c', 'Hi')

    assert_requested stub
  end

  def test_send_to_contact_needs_a_contact_and_a_message
    error = assert_raises(ArgumentError) { @client.sms.send_to_contact('', 'Hi') }
    assert_equal 'Contact ID is required', error.message
    error = assert_raises(ArgumentError) { @client.sms.send_to_contact('c7f1', '') }
    assert_equal 'Message is required', error.message

    assert_not_requested :post, /v2\/messages\/contact/
  end

  def test_send_to_contact_raises_what_the_api_refuses_with
    stub_request(:post, "#{@client.base_url}/v2/messages/contact/missing/send")
      .to_return(status: 404, body: { message: 'Contact not found.' }.to_json)

    error = assert_raises(CCAI::Error) { @client.sms.send_to_contact('missing', 'Hi') }

    assert_match(/API Error: 404/, error.message)
    assert_match(/Contact not found\./, error.message)
  end

end
