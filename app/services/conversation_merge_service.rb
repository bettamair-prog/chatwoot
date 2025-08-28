class ConversationMergeService
  attr_reader :conversations, :account

  def initialize(conversations, account)
    @conversations = conversations
    @account = account
  end

  def perform
    Rails.logger.info "[ConversationMergeService] Processing #{@conversations.count} conversations"
    
    # Группируем разговоры по контактам
    conversations_by_contact = @conversations.group_by(&:contact_id)
    Rails.logger.info "[ConversationMergeService] Grouped into #{conversations_by_contact.keys.count} contacts: #{conversations_by_contact.transform_values(&:count)}"
    
    merged_conversations = []
    
    conversations_by_contact.each do |contact_id, contact_conversations|
      Rails.logger.info "[ConversationMergeService] Processing contact #{contact_id} with #{contact_conversations.length} conversations"
      
      if contact_conversations.length > 1
        # У контакта несколько разговоров - создаем объединенный
        merged_conversation = create_merged_conversation(contact_conversations)
        merged_conversations << merged_conversation
        Rails.logger.info "[ConversationMergeService] Merged #{contact_conversations.length} conversations for contact #{contact_id} -> merged conversation ID: #{merged_conversation.id}"
      else
        # У контакта только один разговор - добавляем как есть
        merged_conversations << contact_conversations.first
        Rails.logger.info "[ConversationMergeService] Single conversation for contact #{contact_id} -> conversation ID: #{contact_conversations.first.id}"
      end
    end
    
    Rails.logger.info "[ConversationMergeService] Result: #{merged_conversations.count} conversations (#{@conversations.count - merged_conversations.count} were merged)"
    merged_conversations
  end

  private

  def create_merged_conversation(conversations)
    Rails.logger.info "[ConversationMergeService] Creating merged conversation from: #{conversations.map(&:id)}"
    
    # Берем основной разговор (самый новый по last_activity_at)
    primary_conversation = conversations.max_by(&:last_activity_at)
    Rails.logger.info "[ConversationMergeService] Primary conversation: #{primary_conversation.id}"
    
    # Собираем все inbox_ids из разговоров
    all_inbox_ids = conversations.map(&:inbox_id).uniq
    Rails.logger.info "[ConversationMergeService] All inbox IDs: #{all_inbox_ids}"
    
    # Собираем все сообщения из всех разговоров
    all_messages = []
    conversations.each do |conv|
      conv_messages = conv.messages.to_a
      Rails.logger.info "[ConversationMergeService] Conversation #{conv.id} has #{conv_messages.count} messages"
      all_messages.concat(conv_messages)
    end
    
    # Сортируем сообщения по времени создания
    all_messages.sort_by!(&:created_at)
    Rails.logger.info "[ConversationMergeService] Total merged messages: #{all_messages.count}"
    
    # Создаем объект объединенного разговора
    merged_conversation = primary_conversation.dup
    merged_conversation.define_singleton_method(:messages) { all_messages }
    merged_conversation.define_singleton_method(:merged_inbox_ids) { all_inbox_ids }
    merged_conversation.define_singleton_method(:merged_conversations) { conversations }
    merged_conversation.define_singleton_method(:is_merged) { true }
    
    # Обновляем метаданные объединенного разговора
    update_merged_conversation_metadata(merged_conversation, conversations)
    
    Rails.logger.info "[ConversationMergeService] Merged conversation created with #{all_messages.count} messages and #{all_inbox_ids.count} inboxes"
    merged_conversation
  end

  def update_merged_conversation_metadata(merged_conversation, conversations)
    # Берем самую новую активность
    latest_activity = conversations.map(&:last_activity_at).compact.max
    merged_conversation.define_singleton_method(:last_activity_at) { latest_activity }
    
    # Объединяем счетчики непрочитанных сообщений
    total_unread = conversations.sum { |conv| conv.unread_messages.count }
    merged_conversation.define_singleton_method(:unread_count) { total_unread }
    
    # Используем статус основного разговора, но можно настроить логику
    # Например, если хотя бы один разговор открыт, то весь объединенный считается открытым
    has_open = conversations.any? { |conv| conv.status == 'open' }
    if has_open
      merged_conversation.define_singleton_method(:status) { 'open' }
    end
    
    Rails.logger.info "[ConversationMergeService] Updated metadata: latest_activity=#{latest_activity}, total_unread=#{total_unread}, has_open=#{has_open}"
  end
end
