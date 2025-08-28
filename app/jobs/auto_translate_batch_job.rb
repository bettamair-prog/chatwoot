require 'net/http'
require 'net/https'

class AutoTranslateBatchJob < ApplicationJob
  queue_as :default

  def perform
    Rails.logger.info "🔍 [AUTO_TRANSLATE_BATCH] Starting batch translation check"
    
    # Find all accounts with auto-translate enabled hooks
    hooks_with_auto_translate = Integrations::Hook.where(app_id: 'langflow')
                                                  .where("settings->>'auto_translate_enabled' = 'true'")
                                                  .where("settings->>'endpoint_type' = 'translate_spanish_to_russian'")
    
    return if hooks_with_auto_translate.empty?
    
    # Check if any Langflow service is available before processing
    available_hooks = hooks_with_auto_translate.select { |hook| service_available?(hook) }
    
    if available_hooks.empty?
      Rails.logger.warn "⚠️ [AUTO_TRANSLATE_BATCH] No Langflow services available, skipping batch processing"
      return
    end

    available_hooks.each do |hook|
      process_untranslated_messages_for_hook(hook)
    end
    
    Rails.logger.info "✅ [AUTO_TRANSLATE_BATCH] Completed batch translation check"
  end

  private

  def process_untranslated_messages_for_hook(hook)
    account = hook.account
    target_language = 'ru' # Default to Russian for now
    
    Rails.logger.info "🔍 [AUTO_TRANSLATE_BATCH] Processing account #{account.id} with hook #{hook.id}"
    
    # Find conversations with auto-translate enabled
    conversations_with_auto_translate = account.conversations
                                               .where("additional_attributes->>'auto_translate_enabled' = 'true'")
                                               .where("additional_attributes->>'auto_translate_language' = ?", target_language)
    
    conversations_with_auto_translate.find_each(batch_size: 50) do |conversation|
      process_untranslated_messages_for_conversation(conversation, hook, target_language)
    end
  end

  def process_untranslated_messages_for_conversation(conversation, hook, target_language)
    # Find messages that need translation - exclude failed translations
    untranslated_messages = conversation.messages
                                       .where(private: false)
                                       .where("content IS NOT NULL AND content != ''")
                                       .where("created_at > ?", 30.days.ago)
                                       .where("translations IS NULL OR NOT translations ? ?", target_language)
                                       .where("content_attributes IS NULL OR NOT content_attributes ? 'translation_failed'")
                                       .limit(10) # Process max 10 messages per conversation per run
    
    untranslated_messages.each do |message|
      Rails.logger.info "🔄 [AUTO_TRANSLATE_BATCH] Queuing translation for message #{message.id} in conversation #{conversation.id}"
      LangflowAutoTranslateJob.perform_later(message, hook)
    end
    
    if untranslated_messages.count > 0
      Rails.logger.info "📋 [AUTO_TRANSLATE_BATCH] Queued #{untranslated_messages.count} messages for translation in conversation #{conversation.id}"
    end
  end

  private

  def service_available?(hook)
    return false unless hook&.settings&.[]('endpoint_url')
    
    # Simple health check - try to connect to the service
    begin
      endpoint_url = hook.settings['endpoint_url']
      health_url = endpoint_url.include?('/api/v1/run/') ? endpoint_url.sub('/api/v1/run/', '/health') : endpoint_url
      uri = URI(health_url)
      response = Net::HTTP.get_response(uri)
      response.code.to_i < 500
    rescue => e
      Rails.logger.debug "🏥 [AUTO_TRANSLATE_BATCH] Health check failed for hook #{hook.id}: #{e.message}"
      false
    end
  end
end
