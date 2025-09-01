class LangflowAudioService
  attr_reader :audio_file, :account, :endpoint_type

  def initialize(audio_file:, account:, endpoint_type: 'voice_to_text')
    @audio_file = audio_file
    @account = account
    @endpoint_type = endpoint_type
  end

  def call
    Rails.logger.info "🎤 Starting Langflow audio transcription..."
    
    return { success: false, error: 'No Langflow integration found' } unless langflow_hook

    Rails.logger.info "✅ Found Langflow hook: #{langflow_hook.settings['endpoint_name']}"
    Rails.logger.info "🔗 Endpoint URL: #{langflow_hook.settings['endpoint_url']}"
    Rails.logger.info "📁 Audio Upload URL: #{audio_upload_url}"

    begin
      # Step 1: Upload audio file to get file_path
      file_path = upload_audio_file
      file_id = @upload_response_data&.dig('id')
      Rails.logger.info "📁 Audio file uploaded with path: #{file_path}"
      Rails.logger.info "🔖 File ID for cleanup: #{file_id}" if file_id
      
      # Step 2: Send file_path to main endpoint for transcription
      langflow_response = call_langflow_api_with_filename(file_path)
      
      Rails.logger.info "📡 Langflow API response: #{langflow_response}"
      
      # Langflow response has 'outputs' array, not 'success' field
      if langflow_response&.dig('outputs')&.any?
        output_text = extract_output_from_response(langflow_response)
        
        Rails.logger.info "🔄 Extracted transcription: #{output_text}"
        
        # Step 3: Delete the audio file from Langflow after successful transcription
        if file_id.present?
          Rails.logger.info "🗑️ Attempting to delete audio file by ID: #{file_id}"
          delete_success = delete_audio_file_by_id(file_id)
          if delete_success
            Rails.logger.info "✅ Audio file cleanup completed"
          else
            Rails.logger.warn "⚠️ Audio file cleanup failed, but transcription was successful"
          end
        end
        
        # Return the transcribed text
        { success: true, output: output_text }
      else
        error_msg = 'No outputs in Langflow response'
        Rails.logger.error "❌ Langflow transcription failed: #{error_msg}"
        
        # Clean up the uploaded file even on transcription failure
        if file_id.present?
          Rails.logger.info "🗑️ Cleaning up audio file after transcription failure by ID: #{file_id}"
          delete_audio_file_by_id(file_id)
        end
        
        { success: false, error: error_msg }
      end
    rescue StandardError => e
      Rails.logger.error "💥 Langflow transcription error: #{e.message}"
      Rails.logger.error "🔍 Backtrace: #{e.backtrace.first(5).join('\n')}"
      
      # Clean up the uploaded file on exception
      if defined?(file_id) && file_id.present?
        Rails.logger.info "🗑️ Cleaning up audio file after exception by ID: #{file_id}"
        delete_audio_file_by_id(file_id)
      end
      
      { success: false, error: e.message }
    end
  end

  private

  def langflow_hook
    return @langflow_hook if defined?(@langflow_hook)

    hooks = account.hooks.where(app_id: 'langflow', status: 'enabled').to_a
    
    Rails.logger.info "🔍 [WHISPER] Found #{hooks.length} Langflow hooks total"
    
    # Log all hooks for debugging
    hooks.each_with_index do |hook, index|
      Rails.logger.info "🔍 [WHISPER] Hook #{index + 1}:"
      Rails.logger.info "🔍 [WHISPER]   - ID: #{hook.id}"
      Rails.logger.info "🔍 [WHISPER]   - Status: #{hook.status}"
      Rails.logger.info "🔍 [WHISPER]   - Settings: #{hook.settings.inspect}"
      Rails.logger.info "🔍 [WHISPER]   - Endpoint type: #{hook.settings&.dig('endpoint_type')}"
    end
    
    # Look for voice-to-text specific endpoint
    @langflow_hook = hooks.find { |h| h.settings&.dig('endpoint_type') == endpoint_type }
    
    if @langflow_hook
      Rails.logger.info "✅ Found voice-to-text endpoint: #{@langflow_hook.settings['endpoint_name']}"
    else
      Rails.logger.error "❌ No hook found with endpoint_type: #{endpoint_type}"
    end
    
    @langflow_hook
  end

  def audio_upload_url
    # Get audio upload URL or build it from main endpoint
    upload_url = langflow_hook.settings['audio_upload_url']
    
    Rails.logger.info "🔧 [WHISPER] Building audio upload URL..."
    Rails.logger.info "🔧 [WHISPER] Configured audio_upload_url: #{upload_url.present? ? upload_url : 'Not configured'}"
    
    if upload_url.present?
      Rails.logger.info "🔧 [WHISPER] Using configured upload URL: #{upload_url}"
      upload_url
    else
      # Auto-build from main endpoint: replace /api/v1/run/... with /api/v2/files
      main_url = langflow_hook.settings['endpoint_url']
      Rails.logger.info "🔧 [WHISPER] Main endpoint URL: #{main_url}"
      return nil unless main_url
      
      # Extract base URL (everything before /api/)
      base_url = main_url.split('/api/').first
      auto_built_url = "#{base_url}/api/v2/files"
      Rails.logger.info "🔧 [WHISPER] Auto-built upload URL: #{auto_built_url}"
      auto_built_url
    end
  end

  def upload_audio_file
    upload_url = audio_upload_url
    api_key = get_api_key
    
    Rails.logger.info "📤 Uploading audio file to: #{upload_url}"
    Rails.logger.info "📁 Audio file size: #{audio_file.size} bytes"
    Rails.logger.info "🔑 Using x-api-key header for file upload"
    
    return nil unless upload_url && api_key

    # Prepare multipart form data for file upload using Langflow v2 format
    response = HTTParty.post(
      upload_url,
      headers: {
        'x-api-key' => api_key
        # Don't set Content-Type - let HTTParty set multipart/form-data automatically
      },
      body: {
        file: audio_file
      },
      timeout: 60
    )

    Rails.logger.info "📤 File upload response status: #{response.code}"
    Rails.logger.info "📤 File upload response headers: #{response.headers}"
    Rails.logger.info "📤 File upload response body: #{response.body}"
    
    if response.success?
      @upload_response_data = JSON.parse(response.body)
      # Langflow v2 returns "path" field with USER_ID/FILE_ID.extension format
      file_path = @upload_response_data['path'] || @upload_response_data['file_path'] || @upload_response_data['filename'] || @upload_response_data['file_name']
      file_id = @upload_response_data['id']
      
      unless file_path
        Rails.logger.error "❌ No file path in upload response: #{response.body}"
        raise StandardError, "File upload succeeded but no file path returned"
      end
      
      Rails.logger.info "✅ File uploaded successfully with path: #{file_path}"
      Rails.logger.info "🔖 File ID for cleanup: #{file_id}" if file_id
      file_path
    else
      Rails.logger.error "❌ File upload failed: #{response.code} - #{response.body}"
      raise StandardError, "File upload failed: HTTP #{response.code}"
    end
  end

  def call_langflow_api_with_filename(file_path)
    endpoint_url = langflow_hook.settings['endpoint_url']
    api_key = get_api_key
    
    Rails.logger.info "🔑 Using API key: #{api_key ? 'Present' : 'Missing'}"
    Rails.logger.info "🎯 Calling endpoint: #{endpoint_url}"
    Rails.logger.info "🏷️ Langflow endpoint_type: #{langflow_hook.settings['endpoint_type']}"
    Rails.logger.info "📁 Using uploaded file_path: #{file_path}"
    
    return nil unless endpoint_url && api_key

    # Prepare the payload for Langflow with file_path (not base64 audio)
    payload = Integrations::Langflow::Templates.build_filename_request(
      file_path,
      component_id: component_id,
      session_id: "chatwoot-audio-#{Time.current.to_i}"
    )
    Rails.logger.info "📦 File path payload prepared: #{payload}"

    # Make HTTP request to Langflow
    response = HTTParty.post(
      endpoint_url,
      headers: {
        'x-api-key' => api_key,
        'Content-Type' => 'application/json'
      },
      body: payload.to_json,
      timeout: 60 # Longer timeout for audio processing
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
    api_key_hook = account.hooks.find_by(
      app_id: 'langflow',
      status: 'enabled'
    )
    api_key_hook&.settings&.dig('api_key')
  end

  def extract_output_from_response(response)
    Rails.logger.info "🔍 Extracting transcription from response..."
    text = Integrations::Langflow::Templates.extract_text_from_response(response)
    if text.present?
      Rails.logger.info "✅ Found transcription: #{text}"
      text
    else
      Rails.logger.error "❌ Could not extract transcription from response"
      Rails.logger.error "🔍 Full response debug: #{response}"
      raise StandardError, "Transcription not found in response"
    end
  end

  def delete_audio_file_by_id(file_id)
    return false unless file_id && @langflow_hook

    # Build delete URL using file ID instead of file path
    delete_url = build_delete_url_by_id(file_id)
    return false unless delete_url

    api_key = get_api_key
    return false unless api_key

    begin
      Rails.logger.info "🗑️ Deleting audio file from Langflow by ID: #{file_id}"
      Rails.logger.info "🗑️ Delete URL: #{delete_url}"

      response = HTTParty.delete(
        delete_url,
        headers: {
          'x-api-key' => api_key,
          'Content-Type' => 'application/json'
        },
        timeout: 30
      )

      Rails.logger.info "🗑️ Delete response status: #{response.code}"
      Rails.logger.info "🗑️ Delete response body: #{response.body}"

      if response.success?
        Rails.logger.info "✅ Audio file deleted successfully from Langflow"
        true
      else
        Rails.logger.warn "⚠️ Failed to delete audio file: HTTP #{response.code}"
        false
      end
    rescue => e
      Rails.logger.error "💥 Error deleting audio file: #{e.message}"
      false
    end
  end

  # Get component ID from Langflow hook settings or default
  def component_id
    @langflow_hook.settings['component_id'] || 'CustomComponent-O0gTH'
  end

  private

  def build_delete_url_by_id(file_id)
    # Get upload URL or build it from main endpoint
    upload_url = @langflow_hook.settings['audio_upload_url']
    
    if upload_url.present?
      # Use configured delete URL: replace /files with /files/{file_id}
      delete_url = "#{upload_url}/#{file_id}"
    else
      # Auto-build from main endpoint
      main_url = @langflow_hook.settings['endpoint_url']
      return nil unless main_url
      
      # Extract base URL and build delete URL
      base_url = main_url.split('/api/').first
      delete_url = "#{base_url}/api/v2/files/#{file_id}"
    end
    
    Rails.logger.info "🔧 [DELETE] Built delete URL by ID: #{delete_url}"
    delete_url
  end
end
