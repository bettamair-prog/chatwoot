require 'json'
require_relative './templates'

class Integrations::Langflow::ProcessorService
  include HTTParty
  
  attr_reader :hook, :message, :target_language

  def initialize(hook:, message:, target_language: 'ru')
    @hook = hook
    @message = message
    @target_language = target_language
  end

  def perform
    return unless valid_hook?
    return unless translation_flow?
    
    translate_message
  end

  private

  def valid_hook?
    hook.present? && hook.enabled? && hook.settings.present?
  end

  def translation_flow?
    s = hook.settings || {}
    # Accept either legacy flow-based config or direct endpoint-based config
    # - Legacy: flow_type == 'translate_russian_to_spanish'
    # - New: endpoint_type == 'translate_russian_to_spanish' or 'translate_spanish_to_russian' or explicit endpoint_url
    # - Or constructable from base_url + flow_id
    s['flow_type'] == 'translate_russian_to_spanish' ||
      s['endpoint_type'] == 'translate_russian_to_spanish' ||
      s['endpoint_type'] == 'translate_spanish_to_russian' ||
      s['endpoint_url'].present? ||
      (s['base_url'].present? && s['flow_id'].present?)
  end

  def translate_message
  response = call_langflow_api
  if response.nil?
    Rails.logger.warn('[Langflow] Skipping call: endpoint is nil or config invalid')
    return
  end
  unless response.success?
    Rails.logger.error("[Langflow] HTTP #{response.code} calling endpoint: #{langflow_endpoint} body=#{response.body.to_s.tr('\n', ' ')[0..500]}")
    return
  end
  Rails.logger.info('[Langflow] Received successful response from Langflow, extracting text')
  extract_translation(response)
  rescue StandardError => e
    Rails.logger.error "Langflow translation error: #{e.message}"
    nil
  end

  def call_langflow_api
    endpoint = langflow_endpoint
    return nil if endpoint.blank?
  Rails.logger.info("[Langflow] POSTing to #{endpoint} with 120s timeout")
  self.class.post(
      endpoint,
      body: build_request_body.to_json,
      headers: request_headers,
  timeout: 120
    )
  end

  def langflow_endpoint
  # Prefer explicit endpoint_url if provided; fallback to base_url + flow_id
  endpoint = hook.settings['endpoint_url']
  return endpoint if endpoint.present?

  base_url = hook.settings['base_url']&.chomp('/')
  flow_id = hook.settings['flow_id']
  return nil if base_url.blank? || flow_id.blank?
  constructed = "#{base_url}/api/v1/run/#{flow_id}"
  Rails.logger.info("[Langflow] Constructed endpoint from base_url + flow_id: #{constructed}")
  constructed
  end

  def request_headers
    {
      'Content-Type' => 'application/json',
      'Authorization' => "Bearer #{api_key}",
      'X-API-Key' => api_key
    }
  end

  def api_key
    # Use global LangFlow API key from Super Admin settings first
    global_api_key = InstallationConfig.find_by(name: 'LANGFLOW_API_KEY')&.value
    return global_api_key if global_api_key.present?

    # Fallback to individual hook settings (for backward compatibility)
    hook.settings['api_key']
  end

  def build_request_body
  # Use shared template to match the expected schema
  session_id = message.id.to_s
  payload = Integrations::Langflow::Templates.build_text_request(translation_content, session_id: session_id)
  Rails.logger.info("[Langflow] Request payload built (keys): #{payload.keys}, session_id=#{session_id}")
  payload
  end

  def detect_source_language
    # Try to detect from conversation attributes first
    conversation_language = message.conversation.additional_attributes['conversation_language']
    return conversation_language if conversation_language.present?
    
    # Default to Spanish as mentioned in requirements
    'es'
  end

  def extract_translation(response)
  parsed_response = JSON.parse(response.body)
  returned_session = parsed_response['session_id']
  Rails.logger.info("[Langflow] Response session_id=#{returned_session}") if returned_session
  extracted = Integrations::Langflow::Templates.extract_text_from_response(parsed_response)
  if extracted.to_s.strip.empty?
    Rails.logger.info('[Langflow] Extracted translation is empty')
  else
    Rails.logger.info("[Langflow] Extracted translation length=#{extracted.length}")
  end
  extracted
  rescue JSON::ParserError => e
    Rails.logger.error "Failed to parse Langflow response: #{e.message}"
    nil
  end

  # Parity with GoogleTranslate::ProcessorService
  def email_channel?
    message&.inbox&.email?
  end

  def email_content
    @email_content ||= {
      html: message.content_attributes.dig('email', 'html_content', 'full'),
      text: message.content_attributes.dig('email', 'text_content', 'full'),
      content_type: message.content_attributes.dig('email', 'content_type')
    }
  end

  def html_content_available?
    email_content[:html].present?
  end

  def plain_text_content_available?
    email_content[:content_type]&.include?('text/plain') &&
      email_content[:text].present?
  end

  def translation_content
    return message.content unless email_channel?
    return email_content[:html] if html_content_available?
    return email_content[:text] if plain_text_content_available?

    message.content
  end
end
