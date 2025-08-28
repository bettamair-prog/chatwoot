require 'net/http'
require 'net/https'
require 'timeout'

class LangflowAutoTranslateJob < ApplicationJob
  queue_as :low
  
  # Retry logic for various failure scenarios
  retry_on StandardError, wait: :exponentially_longer, attempts: 5
  retry_on Timeout::Error, wait: 10.seconds, attempts: 3
  retry_on Errno::ECONNREFUSED, wait: 30.seconds, attempts: 3
  retry_on Net::OpenTimeout, wait: 15.seconds, attempts: 3
  
  # Discard job after all retries failed
  discard_on ActiveJob::DeserializationError
  
  def perform(message, hook)
    Rails.logger.info "🔄 [AUTO_TRANSLATE] Starting auto-translation for message #{message.id} (attempt #{executions})"
    
    # Skip if message is empty or already has translation
    return if message.content.blank?
    return if message.translations&.[]('ru').present?
    
    # Check if service is available before attempting translation
    unless service_available?(hook)
      Rails.logger.warn "⚠️ [AUTO_TRANSLATE] Langflow service unavailable, will retry later"
      raise "Langflow service is not available"
    end
    
    # Get target language from hook settings
    target_language = hook.settings&.[]('auto_translate_default_language') || 'ru'
    endpoint_type = hook.settings&.[]('endpoint_type')
    
    Rails.logger.info "🔄 [AUTO_TRANSLATE] Translating to #{target_language} using #{endpoint_type}"
    
    # Use LangflowService to translate
    service = LangflowService.new(
      message: message,
      target_language: target_language,
      endpoint_type: endpoint_type
    )
    
    result = service.call
    
    if result[:success]
      # Update message with translation
      translations = message.translations || {}
      translations[target_language] = result[:output]
      
      message.update!(translations: translations)
      
      Rails.logger.info "✅ [AUTO_TRANSLATE] Successfully translated message #{message.id} to #{target_language}"
      Rails.logger.info "🔄 [AUTO_TRANSLATE] Translation: #{result[:output]}"
      
      # Broadcast the updated message to update UI
      Rails.application.config.dispatcher.dispatch(
        'message.updated',
        Time.zone.now,
        message: message
      )
    else
      error_message = result[:error] || 'Unknown error'
      Rails.logger.error "❌ [AUTO_TRANSLATE] Failed to translate message #{message.id}: #{error_message}"
      
      # Different handling based on error type
      case error_message
      when /timeout|connection/i
        Rails.logger.warn "🔄 [AUTO_TRANSLATE] Network issue, will retry"
        raise "Network timeout or connection error: #{error_message}"
      when /rate.?limit|too.?many.?requests/i
        Rails.logger.warn "🚦 [AUTO_TRANSLATE] Rate limited, waiting before retry"
        raise "Rate limit exceeded: #{error_message}"
      when /service.?unavailable|502|503|504/i
        Rails.logger.warn "🔧 [AUTO_TRANSLATE] Service temporarily unavailable"
        raise "Service unavailable: #{error_message}"
      else
        Rails.logger.error "💔 [AUTO_TRANSLATE] Permanent error, not retrying: #{error_message}"
        mark_translation_failed(message, error_message)
      end
    end
  rescue StandardError => e
    Rails.logger.error "💥 [AUTO_TRANSLATE] Exception during auto-translation of message #{message.id}: #{e.message}"
    Rails.logger.error "🔍 [AUTO_TRANSLATE] Backtrace: #{e.backtrace.first(5).join('\n')}"
    
    # Re-raise for retry logic unless it's a permanent error
    raise unless permanent_error?(e)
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
      Rails.logger.debug "🏥 [AUTO_TRANSLATE] Health check failed: #{e.message}"
      false
    end
  end

  def permanent_error?(error)
    # Define what constitutes a permanent error that shouldn't be retried
    permanent_patterns = [
      /invalid.?api.?key/i,
      /unauthorized/i,
      /forbidden/i,
      /not.?found/i,
      /bad.?request/i,
      /invalid.?input/i
    ]
    
    permanent_patterns.any? { |pattern| error.message =~ pattern }
  end

  def mark_translation_failed(message, error_reason)
    # Mark the message as having a failed translation attempt
    # This prevents infinite retries for permanently failed messages
    content_attributes = message.content_attributes || {}
    content_attributes['translation_failed'] = {
      'error' => error_reason,
      'failed_at' => Time.current.iso8601,
      'attempts' => executions
    }
    
    message.update_columns(content_attributes: content_attributes)
    Rails.logger.info "🚫 [AUTO_TRANSLATE] Marked message #{message.id} as permanently failed"
  end
end
