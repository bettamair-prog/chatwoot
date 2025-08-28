# Translation monitoring and metrics
Rails.application.configure do
  # Add periodic logging of translation statistics
  if defined?(Sidekiq) && Sidekiq.server?
    Thread.new do
      loop do
        begin
          sleep 1.hour
          
          total_messages = Message.count
          translated_messages = Message.where("translations IS NOT NULL").count
          failed_translations = Message.where("content_attributes ? 'translation_failed'").count
          
          Rails.logger.info "📊 [TRANSLATION_STATS] Total: #{total_messages}, Translated: #{translated_messages}, Failed: #{failed_translations}"
          
          # Log per-account statistics for accounts with auto-translate enabled
          Account.joins(:hooks)
                 .where(hooks: { app_id: 'langflow' })
                 .where("hooks.settings->>'auto_translate_enabled' = 'true'")
                 .find_each do |account|
            
            account_messages = Message.joins(:conversation).where(conversations: { account: account })
            account_total = account_messages.count
            account_translated = account_messages.where("translations IS NOT NULL").count
            account_failed = account_messages.where("content_attributes ? 'translation_failed'").count
            
            if account_total > 0
              Rails.logger.info "📊 [TRANSLATION_STATS] Account #{account.id}: Total: #{account_total}, Translated: #{account_translated}, Failed: #{account_failed}"
            end
          end
          
        rescue StandardError => e
          Rails.logger.error "❌ [TRANSLATION_STATS] Error collecting statistics: #{e.message}"
        end
      end
    end
  end
end
