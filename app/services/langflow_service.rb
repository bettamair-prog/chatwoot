class LangflowService
  attr_reader :message, :target_language, :endpoint_type

  def initialize(message:, target_language: 'ru', endpoint_type: nil)
    @message = message
    @target_language = target_language
    @endpoint_type = endpoint_type
  end

  def call
    Rails.logger.info "🧪 Starting Langflow operation for message: #{message.content[0..50]}..."
    
    return { success: false, error: 'No Langflow integration found' } unless langflow_hook

    Rails.logger.info "✅ Found Langflow hook: #{langflow_hook.settings['endpoint_name']}"
    Rails.logger.info "🔗 Endpoint URL: #{langflow_hook.settings['endpoint_url']}"

    begin
  # Call Langflow API
      langflow_response = call_langflow_api
      
      Rails.logger.info "📡 Langflow API response: #{langflow_response}"
      
      # Langflow response has 'outputs' array, not 'success' field
      if langflow_response&.dig('outputs')&.any?
        output_text = extract_output_from_response(langflow_response)
        
        Rails.logger.info "🔄 Extracted output: #{output_text}"
        
        # Return the output - controller will save it
        { success: true, output: output_text }
      else
        error_msg = 'No outputs in Langflow response'
        Rails.logger.error "❌ Langflow operation failed: #{error_msg}"
        { success: false, error: error_msg }
      end
    rescue StandardError => e
      Rails.logger.error "💥 Langflow operation error: #{e.message}"
      Rails.logger.error "🔍 Backtrace: #{e.backtrace.first(5).join('\n')}"
      { success: false, error: e.message }
    end
  end

  private

  def langflow_hook
    return @langflow_hook if defined?(@langflow_hook)

    hooks = message.account.hooks.where(app_id: 'langflow', status: 'enabled').to_a
    
    # If specific endpoint_type is requested, use it
    if endpoint_type.present?
      @langflow_hook = hooks.find { |h| h.settings&.dig('endpoint_type') == endpoint_type }
      Rails.logger.info "🎯 Looking for specific endpoint_type: #{endpoint_type}"
      if @langflow_hook
        Rails.logger.info "✅ Found specific endpoint: #{@langflow_hook.settings['endpoint_name']} (#{@langflow_hook.settings['endpoint_type']})"
        return @langflow_hook
      else
        Rails.logger.warn "❌ No hook found with endpoint_type: #{endpoint_type}"
      end
    end
    
    # Default fallback logic - prefer Spanish->Russian for existing message operations
    @langflow_hook =
      hooks.find { |h| h.settings&.dig('endpoint_type') == 'translate_spanish_to_russian' } ||
      hooks.find { |h| h.settings&.dig('endpoint_type') == 'translate_russian_to_spanish' } ||
      # Fallback: any hook with explicit endpoint_url configured
      hooks.find { |h| h.settings&.dig('endpoint_url').present? }
      
    if @langflow_hook
      Rails.logger.info "🔄 Using fallback endpoint: #{@langflow_hook.settings['endpoint_name']} (#{@langflow_hook.settings['endpoint_type']})"
    else
      Rails.logger.error "❌ No suitable Langflow hook found"
    end
    
    @langflow_hook
  end

  def auto_translate_settings
    @auto_translate_settings ||= {
      max_concurrent_requests: langflow_hook.settings&.[]('auto_translate_max_concurrent_requests')&.to_i || 1,
      default_target_language: langflow_hook.settings&.[]('auto_translate_default_language') || 'ru',
      auto_translate_enabled: langflow_hook.settings&.[]('auto_translate_enabled') || false
    }
  end

  def call_langflow_api
    endpoint_url = langflow_hook.settings['endpoint_url']
    api_key = get_api_key
    
  Rails.logger.info "🔑 Using API key: #{api_key ? 'Present' : 'Missing'}"
  Rails.logger.info "🎯 Calling endpoint: #{endpoint_url}"
  Rails.logger.info "🏷️ Langflow endpoint_type: #{langflow_hook.settings['endpoint_type']}"
    
    return nil unless endpoint_url && api_key

    # Prepare the payload for Langflow using shared template
    payload = Integrations::Langflow::Templates.build_text_request(
      message.content,
      session_id: "chatwoot-#{message.id}-#{Time.current.to_i}"
    )
    Rails.logger.info "📦 Payload: #{payload.to_json}"

    # Make HTTP request to Langflow
    response = HTTParty.post(
      endpoint_url,
      headers: {
        'Content-Type' => 'application/json',
        'Authorization' => "Bearer #{api_key}",
        'X-API-Key' => api_key
      },
      body: payload.to_json,
      timeout: 30
    )

    Rails.logger.info "📊 Response status: #{response.code}"
    Rails.logger.info "📋 Response headers: #{response.headers}"
    
    # Принудительно конвертируем в UTF-8 для избежания проблем кодировки
    response_body = response.body.force_encoding('UTF-8')
    Rails.logger.info "📄 Response body: #{response_body}"

    if response.success?
      JSON.parse(response_body)
    else
      Rails.logger.error "❌ Langflow API error: #{response.code} - #{response_body}"
      { 'success' => false, 'error' => "HTTP #{response.code}: #{response.message}" }
    end
  end

  def get_api_key
    # Use global LangFlow API key from Super Admin settings first
    global_api_key = InstallationConfig.find_by(name: 'LANGFLOW_API_KEY')&.value
    return global_api_key if global_api_key.present?

    # Fallback to individual hook settings (for backward compatibility)
    api_key_hook = message.account.hooks.find_by(
      app_id: 'langflow',
      status: 'enabled'
    )
    api_key_hook&.settings&.dig('api_key')
  end

  def extract_output_from_response(response)
    Rails.logger.info "🔍 Extracting output from response..."
    text = Integrations::Langflow::Templates.extract_text_from_response(response)
    if text.present?
      Rails.logger.info "✅ Found output: #{text}"
      text
    else
      Rails.logger.error "❌ Could not extract output from response"
      Rails.logger.error "🔍 Full response debug: #{response}"
      raise StandardError, "Output not found in response"
    end
  end

end
