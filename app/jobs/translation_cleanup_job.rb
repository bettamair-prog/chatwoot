class TranslationCleanupJob < ApplicationJob
  queue_as :low

  def perform
    Rails.logger.info "🧹 [TRANSLATION_CLEANUP] Starting cleanup of old failed translations"
    
    # Clear translation failures older than 1 hour to allow retry (was 24 hours)
    cutoff_time = 1.hour.ago
    
    # Use separate where clauses to avoid bind arity mismatch and leverage jsonb_exists
    messages_to_cleanup = Message
      .where("jsonb_exists(content_attributes, 'translation_failed')")
      .where("(content_attributes->'translation_failed'->>'failed_at')::timestamp < ?", cutoff_time)
    
    count = 0
    messages_to_cleanup.find_each do |message|
      content_attributes = message.content_attributes || {}
      content_attributes.delete('translation_failed')
      
      message.update_columns(content_attributes: content_attributes)
      count += 1
    end
    
    if count > 0
      Rails.logger.info "🧹 [TRANSLATION_CLEANUP] Cleared #{count} old failed translation markers"
    else
      Rails.logger.info "🧹 [TRANSLATION_CLEANUP] No old failed translations to clean up"
    end
    
    # Also check for and requeue messages that might have been missed
    requeue_missed_messages
    
    Rails.logger.info "✅ [TRANSLATION_CLEANUP] Cleanup completed"
  end

  private

  def requeue_missed_messages
    # Find conversations with auto-translate enabled but messages missing translations
    # that aren't marked as failed and are newer than 1 hour (to avoid reprocessing very recent messages)
    
    accounts_with_auto_translate = Account.joins(:hooks)
                                          .where(hooks: { app_id: 'langflow' })
                                          .where("hooks.settings->>'auto_translate_enabled' = 'true'")
                                          .distinct
    
    accounts_with_auto_translate.each do |account|
      conversations_with_auto_translate = account.conversations
                                                 .where("additional_attributes->>'auto_translate_enabled' = 'true'")
      
      conversations_with_auto_translate.find_each do |conversation|
        target_language = conversation.additional_attributes['auto_translate_language'] || 'ru'
        
        # Find messages that should have been translated but weren't
        # Look for messages in the last 2 hours (was 1 week) to be more responsive
        missed_messages = conversation.messages
                                     .where(private: false)
                                     .where("content IS NOT NULL AND content != ''")
                                     .where("created_at > ? AND created_at < ?", 2.hours.ago, 5.minutes.ago)
                                     .where("translations IS NULL OR NOT translations ? ?", target_language)
                                     .where("content_attributes IS NULL OR NOT content_attributes ? 'translation_failed'")
                                     .limit(10) # Increased limit since we're running more frequently
        
        if missed_messages.any?
          hook = account.hooks.where(app_id: 'langflow')
                             .where("settings->>'auto_translate_enabled' = 'true'")
                             .first
          
          if hook
            missed_messages.each do |message|
              Rails.logger.info "🔄 [TRANSLATION_CLEANUP] Requeuing missed message #{message.id}"
              LangflowAutoTranslateJob.perform_later(message, hook)
            end
          end
        end
      end
    end
  end
end
