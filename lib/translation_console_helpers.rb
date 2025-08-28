# Rails console helper methods for translation debugging
# Load this file in Rails console with: load Rails.root.join('lib/translation_console_helpers.rb')

module TranslationConsoleHelpers
  # Reset failed translation status for a specific message
  def reset_translation_failed(message_id)
    message = Message.find(message_id)
    if message.content_attributes&.dig('translation_failed')
      content_attributes = message.content_attributes.dup
      content_attributes.delete('translation_failed')
      message.update!(content_attributes: content_attributes)
      puts "✅ Reset failed translation status for message #{message_id}"
    else
      puts "ℹ️ Message #{message_id} doesn't have failed translation status"
    end
  end

  # Reset failed translation status for all messages in a conversation
  def reset_conversation_translation_failures(conversation_id)
    conversation = Conversation.find(conversation_id)
    count = 0
    
    conversation.messages.where("content_attributes::text LIKE '%translation_failed%'").find_each do |message|
      content_attributes = message.content_attributes.dup
      content_attributes.delete('translation_failed')
      message.update!(content_attributes: content_attributes)
      count += 1
    end
    
    puts "✅ Reset failed translation status for #{count} messages in conversation #{conversation_id}"
  end

  # Show translation statistics for an account
  def translation_stats(account_id = nil)
    if account_id
      account = Account.find(account_id)
      messages = Message.joins(:conversation).where(conversations: { account: account })
    else
      messages = Message
    end
    
    total = messages.count
    with_translations = messages.where.not(translations: nil).count
    failed = messages.where("content_attributes::text LIKE '%translation_failed%'").count
    
    puts "📊 Translation Statistics#{account_id ? " for Account #{account_id}" : " (Global)"}:"
    puts "   Total messages: #{total}"
    puts "   With translations: #{with_translations} (#{(with_translations.to_f / total * 100).round(1)}%)"
    puts "   Failed translations: #{failed} (#{(failed.to_f / total * 100).round(1)}%)"
  end

  # Manually trigger translation for a specific message
  def trigger_translation(message_id)
    message = Message.find(message_id)
    conversation = message.conversation
    account = conversation.account
    
    hook = account.hooks.where(app_id: 'langflow')
                       .where("settings->>'auto_translate_enabled' = 'true'")
                       .first
    
    if hook
      puts "🚀 Triggering translation for message #{message_id}..."
      LangflowAutoTranslateJob.perform_later(message, hook)
      puts "✅ Translation job queued"
    else
      puts "❌ No Langflow hook with auto-translate enabled found for this account"
    end
  end

  # Check Langflow service availability
  def check_langflow_service
    begin
      # Try to get the Langflow URL from secrets or environment
      langflow_url = Rails.application.secrets.langflow_url || ENV['LANGFLOW_URL'] || 'http://localhost:7860'
      response = Net::HTTP.get_response(URI("#{langflow_url}/health"))
      
      if response.code.to_i < 400
        puts "✅ Langflow service is available"
        puts "   Status: #{response.code}"
        puts "   Response: #{response.body}"
      else
        puts "⚠️ Langflow service returned non-success status: #{response.code}"
      end
    rescue Timeout::Error
      puts "❌ Langflow service is not responding (timeout)"
    rescue StandardError => e
      puts "❌ Error checking Langflow service: #{e.message}"
    end
  end

  # Show recent translation activity
  def recent_translation_activity(limit = 20)
    puts "📈 Recent Translation Activity (last #{limit} messages with translations):"
    
    Message.where.not(translations: nil)
           .order(updated_at: :desc)
           .limit(limit)
           .each do |message|
      languages = message.translations&.keys&.join(', ') || 'none'
      status = message.content_attributes&.dig('translation_failed') ? '❌ Failed' : '✅ Success'
      puts "   #{message.id}: #{languages} - #{status} - #{message.updated_at.strftime('%Y-%m-%d %H:%M:%S')}"
    end
  end
end

# Include the module in the main namespace for console use
include TranslationConsoleHelpers

puts "🔧 Translation console helpers loaded!"
puts "Available methods:"
puts "  - reset_translation_failed(message_id)"
puts "  - reset_conversation_translation_failures(conversation_id)"
puts "  - translation_stats(account_id = nil)"
puts "  - trigger_translation(message_id)"
puts "  - check_langflow_service"
puts "  - recent_translation_activity(limit = 20)"
