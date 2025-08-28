class AutoTranslateJob < ApplicationJob
  queue_as :low
  
  def perform(message_id, target_language = nil)
    # Delegate to the existing Sidekiq worker
    AutoTranslateWorker.new.perform(message_id, target_language)
  end
end
