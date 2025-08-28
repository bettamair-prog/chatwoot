class LangflowAudioWorker
  include Sidekiq::Worker
  sidekiq_options queue: :high, retry: 2  # ВЫСОКИЙ приоритет над автопереводом!

  def perform(audio_file_path, account_id, endpoint_type = 'voice_to_text', callback_data = {})
    Rails.logger.info "[LangflowAudioWorker] Starting audio transcription for account #{account_id}"
    
    account = Account.find(account_id)
    
    # Read the temporary audio file
    audio_file = File.open(audio_file_path, 'rb') do |file|
      ActionDispatch::Http::UploadedFile.new(
        tempfile: file,
        filename: File.basename(audio_file_path),
        type: 'audio/mpeg'
      )
    end
    
    # Process audio through LangflowAudioService
    service = LangflowAudioService.new(
      audio_file: audio_file,
      account: account,
      endpoint_type: endpoint_type
    )
    
    result = service.call
    
    if result[:success]
      Rails.logger.info "[LangflowAudioWorker] ✅ Audio transcription successful"
      
      # Here you can add callback logic, e.g.:
      # - Update message with transcription
      # - Send WebSocket notification
      # - Call webhook
      
      handle_success_callback(result, callback_data)
    else
      Rails.logger.error "[LangflowAudioWorker] ❌ Audio transcription failed: #{result[:error]}"
      handle_error_callback(result, callback_data)
    end
    
  rescue StandardError => e
    Rails.logger.error "[LangflowAudioWorker] Exception: #{e.message}"
    Rails.logger.error e.backtrace.first(5).join('\n')
    raise e
  ensure
    # Clean up temporary file
    File.delete(audio_file_path) if File.exist?(audio_file_path)
  end

  private

  def handle_success_callback(result, callback_data)
    # Implement success callback logic based on your needs
    # For example, if this was triggered from a conversation:
    if callback_data['conversation_id'] && callback_data['message_id']
      conversation = Conversation.find(callback_data['conversation_id'])
      message = conversation.messages.find(callback_data['message_id'])
      
      # Update message with transcription
      message.update!(
        content: result[:transcription],
        content_attributes: (message.content_attributes || {}).merge(
          'audio_transcribed' => true,
          'original_audio_processed' => true
        )
      )
      
      Rails.logger.info "[LangflowAudioWorker] Updated message #{message.id} with transcription"
    end
  end

  def handle_error_callback(result, callback_data)
    # Implement error callback logic
    Rails.logger.error "[LangflowAudioWorker] Failed to transcribe audio: #{result[:error]}"
    
    if callback_data['conversation_id'] && callback_data['message_id']
      message = Message.find(callback_data['message_id'])
      message.update!(
        content_attributes: (message.content_attributes || {}).merge(
          'audio_transcription_failed' => true,
          'transcription_error' => result[:error]
        )
      )
    end
  end
end
