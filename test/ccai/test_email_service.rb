# frozen_string_literal: true

# Copyright (c) 2025 CloudContactAI LLC
# Licensed under the MIT License. See LICENSE in the project root for license information.

require 'test_helper'

class TestEmailService < Minitest::Test
  def setup
    @config = CCAI::Config.new(
      client_id: 'test_client_id',
      api_key: 'test_api_key'
    )
    @client = CCAI::Client.new(@config)
    @email_service = @client.email
  end

  def test_send_single_email
    stub_request(:post, "https://email-campaigns.cloudcontactai.com/api/v1/campaigns")
      .with(
        headers: {
          'Authorization' => 'Bearer test_api_key',
          'Content-Type' => 'application/json',
          'AccountId' => 'test_client_id',
          'ClientId' => 'test_client_id'
        }
      )
      .to_return(status: 200, body: '{"id": "123", "status": "sent"}', headers: { 'Content-Type' => 'application/json' })

    response = @email_service.send_single(
      'John',
      'Doe',
      'john@example.com',
      'Test Subject',
      '<p>Test message</p>',
      'sender@example.com',
      'reply@example.com',
      'Test Sender',
      'Test Campaign'
    )

    assert_equal '123', response['id']
    assert_equal 'sent', response['status']
  end

  def test_send_campaign
    stub_request(:post, "https://email-campaigns.cloudcontactai.com/api/v1/campaigns")
      .to_return(status: 200, body: '{"campaignId": "456", "messagesSent": 2}', headers: { 'Content-Type' => 'application/json' })

    campaign = {
      subject: 'Test Subject',
      title: 'Test Campaign',
      message: '<p>Hello ${firstName}</p>',
      senderEmail: 'sender@example.com',
      replyEmail: 'reply@example.com',
      senderName: 'Test Sender',
      accounts: [
        { firstName: 'John', lastName: 'Doe', email: 'john@example.com', phone: '' },
        { firstName: 'Jane', lastName: 'Smith', email: 'jane@example.com', phone: '' }
      ],
      campaignType: 'EMAIL',
      addToList: 'noList',
      contactInput: 'accounts',
      fromType: 'single',
      senders: []
    }

    response = @email_service.send_campaign(campaign)

    assert_equal '456', response['campaignId']
    assert_equal 2, response['messagesSent']
  end

  def test_send_campaign_with_progress_callback
    stub_request(:post, "https://email-campaigns.cloudcontactai.com/api/v1/campaigns")
      .to_return(status: 200, body: '{"campaignId": "789"}', headers: { 'Content-Type' => 'application/json' })

    progress_messages = []
    options = CCAI::SMS::Options.new(
      on_progress: ->(status) { progress_messages << status }
    )

    campaign = {
      subject: 'Test Subject',
      title: 'Test Campaign',
      message: '<p>Test</p>',
      senderEmail: 'sender@example.com',
      replyEmail: 'reply@example.com',
      senderName: 'Test Sender',
      accounts: [{ firstName: 'John', lastName: 'Doe', email: 'john@example.com', phone: '' }],
      campaignType: 'EMAIL',
      addToList: 'noList',
      contactInput: 'accounts',
      fromType: 'single',
      senders: []
    }

    @email_service.send_campaign(campaign, options)

    assert_includes progress_messages, 'Preparing to send email campaign'
    assert_includes progress_messages, 'Sending email campaign'
    assert_includes progress_messages, 'Email campaign sent successfully'
  end

  def test_validation_errors
    assert_raises(ArgumentError) do
      @email_service.send_campaign({ accounts: [] })
    end

    assert_raises(ArgumentError) do
      @email_service.send_campaign({ accounts: [{}] })
    end

    assert_raises(ArgumentError) do
      @email_service.send_campaign({
        subject: 'Test',
        title: 'Test',
        message: 'Test',
        senderEmail: 'test@example.com',
        replyEmail: 'test@example.com',
        senderName: 'Test',
        accounts: [{ firstName: 'John' }]
      })
    end
  end

  def test_send_campaign_with_custom_account_id_and_data
    stub_request(:post, "https://email-campaigns.cloudcontactai.com/api/v1/campaigns")
      .with(
        body: hash_including(
          accounts: [hash_including(
            firstName: 'John',
            customAccountId: 'ext-id-123',
            data: { tier: 'gold', locale: 'en-US' }
          )]
        )
      )
      .to_return(
        status: 200,
        body: { id: '123', status: 'PENDING', message: 'Email sent', responseId: 'resp-xyz' }.to_json,
        headers: { 'Content-Type' => 'application/json' }
      )

    campaign = {
      subject: 'Test', title: 'Test', message: '<p>Test</p>',
      senderEmail: 'sender@example.com', replyEmail: 'reply@example.com',
      senderName: 'Sender',
      accounts: [{
        firstName: 'John', lastName: 'Doe', email: 'john@example.com', phone: '',
        customAccountId: 'ext-id-123',
        data: { tier: 'gold', locale: 'en-US' }
      }],
      campaignType: 'EMAIL', addToList: 'noList', contactInput: 'accounts',
      fromType: 'single', senders: []
    }

    response = @email_service.send_campaign(campaign)

    assert_equal '123', response['id']
    assert_equal 'Email sent', response['message']
    assert_equal 'resp-xyz', response['responseId']
  end

  def test_send_single_with_data_and_custom_account_id
    stub_request(:post, "https://email-campaigns.cloudcontactai.com/api/v1/campaigns")
      .with(
        body: hash_including(
          accounts: [hash_including(
            firstName: 'Bob',
            customAccountId: 'ext-id-456',
            data: { city: 'Miami', plan: 'premium' }
          )]
        )
      )
      .to_return(status: 200, body: '{"id": "789", "status": "sent"}', headers: { 'Content-Type' => 'application/json' })

    response = @email_service.send_single(
      'Bob', 'Smith', 'bob@example.com',
      'Hello', '<p>Hi Bob</p>',
      'sender@example.com', 'reply@example.com', 'Sender', 'Campaign',
      nil,
      data: { city: 'Miami', plan: 'premium' },
      custom_account_id: 'ext-id-456'
    )

    assert_equal '789', response['id']
  end

  def test_email_uses_client_url_not_hardcoded
    config = CCAI::Config.new(
      client_id: 'test_client_id',
      api_key: 'test_api_key',
      use_test_environment: true
    )
    client = CCAI::Client.new(config)

    stub_request(:post, "https://email-campaigns-test-cloudcontactai.allcode.com/api/v1/campaigns")
      .to_return(status: 200, body: '{"id":"1"}', headers: { 'Content-Type' => 'application/json' })

    response = client.email.send_single(
      'John', 'Doe', 'john@example.com',
      'Subject', '<p>Msg</p>',
      'sender@example.com', 'reply@example.com', 'Sender', 'Title'
    )

    assert_equal '1', response['id']
  end

  def test_send_to_contact
    saved = {
      messageId: 98231, campaignId: 4410, contactId: 'c7f1', email: 'jane@example.com',
      subject: 'Your appointment on Friday', senderEmail: 'support@acme.com', senderName: 'Acme Support',
      replyEmail: 'help@acme.com', status: 'PENDING'
    }
    stub = stub_request(:post, 'https://email-campaigns.cloudcontactai.com/api/v1/contacts/c7f1/send')
      .with(
        body: { subject: 'Your appointment on Friday', message: '<p>Hi ${firstName}</p>' }.to_json,
        headers: {
          'Authorization' => 'Bearer test_api_key',
          'Content-Type' => 'application/json',
          'AccountId' => 'test_client_id',
          'ClientId' => 'test_client_id'
        }
      )
      .to_return(status: 201, body: saved.to_json, headers: { 'Content-Type' => 'application/json' })

    response = @email_service.send_to_contact('c7f1', 'Your appointment on Friday', '<p>Hi ${firstName}</p>')

    assert_requested stub, times: 1
    assert_equal 98231, response['messageId']
    assert_equal 'PENDING', response['status']
    assert_equal 'support@acme.com', response['senderEmail']
  end

  def test_send_to_contact_sends_the_sender_name_and_reply_to_when_given
    stub = stub_request(:post, 'https://email-campaigns.cloudcontactai.com/api/v1/contacts/c7f1/send')
      .with(body: {
        subject: 'Subject', message: '<p>Hi</p>', senderEmail: 'support@acme.com',
        senderName: 'Acme Support', replyEmail: 'help@acme.com'
      }.to_json)
      .to_return(status: 201, body: { messageId: 1, status: 'PENDING' }.to_json)

    @email_service.send_to_contact('c7f1', 'Subject', '<p>Hi</p>', 'support@acme.com', 'Acme Support', 'help@acme.com')

    assert_requested stub
  end

  def test_send_to_contact_encodes_the_contact_id
    stub = stub_request(:post, 'https://email-campaigns.cloudcontactai.com/api/v1/contacts/a%20b%2Fc/send')
      .to_return(status: 201, body: { messageId: 1 }.to_json)

    @email_service.send_to_contact('a b/c', 'Subject', '<p>Hi</p>')

    assert_requested stub
  end

  def test_send_to_contact_needs_a_contact_a_subject_and_a_message
    assert_equal 'Contact ID is required', assert_raises(ArgumentError) { @email_service.send_to_contact('', 'S', '<p>Hi</p>') }.message
    assert_equal 'Subject is required', assert_raises(ArgumentError) { @email_service.send_to_contact('c7f1', '', '<p>Hi</p>') }.message
    assert_equal 'Message content is required', assert_raises(ArgumentError) { @email_service.send_to_contact('c7f1', 'S', '') }.message

    assert_not_requested :post, /contacts/
  end

  def test_send_to_contact_raises_what_the_api_refuses_with
    stub_request(:post, 'https://email-campaigns.cloudcontactai.com/api/v1/contacts/c7f1/send')
      .to_return(status: 400, body: { message: 'This contact unsubscribed from emails.' }.to_json)

    error = assert_raises(CCAI::Error) { @email_service.send_to_contact('c7f1', 'Subject', '<p>Hi</p>') }

    assert_match(/API Error: 400/, error.message)
    assert_match(/This contact unsubscribed from emails\./, error.message)
  end

  def test_get_senders
    senders = [
      { senderEmail: 'support@acme.com', senderName: 'Acme Support', replyEmail: 'help@acme.com', default: true },
      { senderEmail: 'sales@acme.com', senderName: nil, replyEmail: 'sales@acme.com', default: false }
    ]
    stub = stub_request(:get, 'https://email-campaigns.cloudcontactai.com/api/v1/contacts/senders')
      .with(headers: { 'Authorization' => 'Bearer test_api_key', 'AccountId' => 'test_client_id', 'ClientId' => 'test_client_id' })
      .to_return(status: 200, body: senders.to_json, headers: { 'Content-Type' => 'application/json' })

    result = @email_service.get_senders

    assert_requested stub, times: 1
    assert_equal %w[support@acme.com sales@acme.com], result.map { |sender| sender['senderEmail'] }
    assert_equal true, result.first['default']
    assert_equal false, result.last['default']
    assert_nil result.last['senderName']
  end

  def test_get_senders_of_a_client_without_an_email_provider_is_empty
    stub_request(:get, 'https://email-campaigns.cloudcontactai.com/api/v1/contacts/senders')
      .to_return(status: 200, body: '[]')

    assert_equal [], @email_service.get_senders
  end

  def test_get_senders_raises_what_the_api_refuses_with
    stub_request(:get, 'https://email-campaigns.cloudcontactai.com/api/v1/contacts/senders')
      .to_return(status: 401, body: '{}')

    error = assert_raises(CCAI::Error) { @email_service.get_senders }

    assert_match(/API Error: 401/, error.message)
  end

end
