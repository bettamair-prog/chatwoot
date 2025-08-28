class AutoTranslateWorker
  include Sidekiq::Worker
  sidekiq_options queue: :low, retry: 3

  # Redis key for tracking concurrent translations per account
  CONCURRENT_TRANSLATIONS_KEY = 'auto_translate:concurrent:%d'
  
  def perform(message_id, target_language = nil)
    message = Message.find(message_id)
    account = message.account
    
    # ONLY check if conversation has auto_translate enabled
    return unless message.conversation.auto_translate_enabled?
    
    # Get translation service to check settings
    translation_service = LangflowService.new(message: message, target_language: target_language)
    return unless translation_service.send(:langflow_hook) # Check if Langflow integration exists
    
    settings = translation_service.send(:auto_translate_settings)
    
    # Use conversation's configured language or hook's default or provided
    target_language ||= message.conversation.auto_translate_language || settings[:default_target_language]
    
    # Skip if already translated to target language
    return if message.translations&.dig(target_language).present?
    
    # Skip if message is empty or too short
    return if message.content.blank? || message.content.strip.length < 2
    
    # Check concurrent translation limits
    max_concurrent = settings[:max_concurrent_requests]
    redis_key = CONCURRENT_TRANSLATIONS_KEY % account.id
    
    # Use Redis to track concurrent translations
    current_count = Redis::Alfred.get(redis_key).to_i
    
    if current_count >= max_concurrent
      # Re-queue with delay if limit reached
      Rails.logger.info "[AutoTranslateWorker] Translation limit reached (#{current_count}/#{max_concurrent}), re-queuing message #{message.id}"
      AutoTranslateJob.set(wait: 30.seconds).perform_later(message_id, target_language)
      return
    end
    
    # Increment counter before processing
    Redis::Alfred.setex(redis_key, current_count + 1, 300) # 5 minute expiry
    
    Rails.logger.info "[AutoTranslateWorker] Translating message #{message.id} to #{target_language} (#{current_count + 1}/#{max_concurrent})"
    
    # Use the existing translation service
    result = LangflowService.new(
      message: message, 
      target_language: target_language
    ).call
    
    if result[:success] && result[:output].present?
      # Save translation without triggering update events
      translations = (message.translations || {}).merge(target_language => result[:output])
      message.instance_variable_set(:@skip_update_events, true)
      message.update!(translations: translations)
      
      Rails.logger.info "[AutoTranslateWorker] Successfully translated message #{message.id}"
    else
      Rails.logger.error "[AutoTranslateWorker] Translation failed for message #{message.id}: #{result[:error]}"
    end
    
  rescue StandardError => e
    Rails.logger.error "[AutoTranslateWorker] Error translating message #{message.id}: #{e.message}"
    Rails.logger.error e.backtrace.first(5).join('\n')
    raise e
  ensure
    # Always decrement counter when done (success or failure)
    current_count = Redis::Alfred.get(redis_key).to_i
    if current_count > 0
      Redis::Alfred.setex(redis_key, current_count - 1, 300)
    end
  end
end
