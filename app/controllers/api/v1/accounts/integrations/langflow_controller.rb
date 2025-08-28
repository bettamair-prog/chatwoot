class Api::V1::Accounts::Integrations::LangflowController < Api::V1::Accounts::BaseController
  before_action :check_admin_authorization?

  def create
    # Check for duplicate endpoint_type if endpoint_type is provided
    endpoint_type = hook_params.dig(:settings, :endpoint_type)
    if endpoint_type.present?
      existing_hook = Current.account.hooks.where(app_id: 'langflow')
                                          .where("settings ->> 'endpoint_type' = ?", endpoint_type)
                                          .first
      
      if existing_hook
        return render json: { 
          error: "Endpoint type '#{endpoint_type}' already exists. Each endpoint type can only be configured once." 
        }, status: :unprocessable_entity
      end
    end

    @hook = Current.account.hooks.create!(hook_params)
    render json: { success: true, hook: @hook }
  rescue StandardError => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  def show
    @hook = Current.account.hooks.find_by!(app_id: 'langflow')
    render json: @hook
  end

  def update
    @hook = Current.account.hooks.find_by!(id: params[:id], app_id: 'langflow')
    @hook.update!(hook_params)
    render json: { success: true, hook: @hook }
  rescue StandardError => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  def auto_translate_settings
    # Find hook specifically for Spanish → Russian translation
    @hook = Current.account.hooks.where(
      app_id: 'langflow', 
      status: 'enabled'
    ).find { |h| h.settings&.[]('endpoint_type') == 'translate_spanish_to_russian' }
    
    if @hook
      settings = {
        auto_translate_enabled: @hook.settings&.[]('auto_translate_enabled') || false,
        auto_translate_default_language: @hook.settings&.[]('auto_translate_default_language') || 'ru',
        auto_translate_max_concurrent_requests: @hook.settings&.[]('auto_translate_max_concurrent_requests')&.to_i || 1
      }
      render json: { success: true, settings: settings }
    else
      render json: { success: false, error: 'No Spanish → Russian Langflow integration found' }, status: :not_found
    end
  end

  def destroy
    if params[:id]
      # Delete specific hook by ID
      @hook = Current.account.hooks.find_by!(id: params[:id], app_id: 'langflow')
      @hook.destroy!
      render json: { success: true, message: "Endpoint deleted successfully" }
    else
      # Delete all langflow hooks (legacy behavior)
      @hooks = Current.account.hooks.where(app_id: 'langflow')
      @hooks.destroy_all
      render json: { success: true, message: "All Langflow endpoints deleted" }
    end
  rescue ActiveRecord::RecordNotFound
    render json: { error: 'Hook not found' }, status: :not_found
  end

  # Endpoint для обработки аудио (voice-to-text)
  def transcribe_audio
    Rails.logger.info "🎤 [WHISPER] Starting audio transcription request"
    Rails.logger.info "🎤 [WHISPER] Account ID: #{Current.account.id}"
    
    audio_file = params[:audio]
    endpoint_type = 'voice_to_text'
    
    Rails.logger.info "🎤 [WHISPER] Endpoint type: #{endpoint_type}"

    if audio_file.blank?
      Rails.logger.error "🎤 [WHISPER] ❌ No audio file provided"
      return render json: { 
        success: false, 
        error: 'Audio file is required' 
      }, status: :bad_request
    end

    # Log detailed audio file information
    Rails.logger.info "🎤 [WHISPER] Audio file received:"
    Rails.logger.info "🎤 [WHISPER]   - Original filename: #{audio_file.original_filename}"
    Rails.logger.info "🎤 [WHISPER]   - Content type: #{audio_file.content_type}"
    Rails.logger.info "🎤 [WHISPER]   - File size: #{audio_file.size} bytes"
    Rails.logger.info "🎤 [WHISPER]   - Tempfile path: #{audio_file.tempfile.path}"

    begin
      Rails.logger.info "🎤 [WHISPER] Initializing LangflowAudioService..."
      
      # Call langflow service for audio transcription
      service = LangflowAudioService.new(
        audio_file: audio_file,
        account: Current.account,
        endpoint_type: endpoint_type
      )

      Rails.logger.info "🎤 [WHISPER] Calling LangflowAudioService..."
      result = service.call

      Rails.logger.info "🎤 [WHISPER] Service result: #{result.inspect}"

      if result[:success]
        Rails.logger.info "🎤 [WHISPER] ✅ Transcription successful: #{result[:output]}"
        render json: { 
          success: true, 
          text: result[:output], # Transcribed text
          endpoint_type: endpoint_type
        }
      else
        Rails.logger.error "🎤 [WHISPER] ❌ Transcription failed: #{result[:error]}"
        render json: { 
          success: false, 
          error: result[:error] 
        }, status: :unprocessable_entity
      end
    rescue StandardError => e
      Rails.logger.error "🎤 [WHISPER] 💥 Exception occurred: #{e.message}"
      Rails.logger.error "🎤 [WHISPER] 🔍 Backtrace: #{e.backtrace.first(5).join('\n')}"
      render json: { 
        success: false, 
        error: e.message 
      }, status: :internal_server_error
    end
  end

  # Универсальный endpoint для выполнения Langflow операций
  def execute
    text = params[:text]
    target_language = params[:target_language] || 'ru'
    endpoint_type = params[:endpoint_type]

    if text.blank?
      return render json: { 
        success: false, 
        error: 'Text parameter is required' 
      }, status: :bad_request
    end

    if endpoint_type.blank?
      return render json: { 
        success: false, 
        error: 'Endpoint type is required' 
      }, status: :bad_request
    end

    # Create a message object for langflow service
    message_to_translate = OpenStruct.new(
      content: text,
      account: Current.account,
      content_attributes: {}
    )

    # Call langflow service - универсальный для любых операций
    service = LangflowService.new(
      message: message_to_translate,
      target_language: target_language,
      endpoint_type: endpoint_type
    )

    result = service.call

    if result[:success]
      render json: { 
        success: true, 
        output: result[:output], # Langflow output - может быть что угодно
        original_input: text,
        target_language: target_language,
        endpoint_type: endpoint_type
      }
    else
      render json: { 
        success: false, 
        error: result[:error] 
      }, status: :unprocessable_entity
    end
  rescue StandardError => e
    Rails.logger.error "Langflow execution error: #{e.message}"
    render json: { 
      success: false, 
      error: e.message 
    }, status: :internal_server_error
  end

  private

  def hook_params
    params.require(:hook).permit(
      :app_id, 
      :inbox_id, 
      :status, 
      settings: [
        :endpoint_url,
        :endpoint_name,
        :endpoint_type,
        :api_key,
        :auto_translate_enabled,
        :auto_translate_default_language,
        :auto_translate_max_concurrent_requests
      ]
    )
  end

  def audio_params
    params.permit(:audio)
  end
end
