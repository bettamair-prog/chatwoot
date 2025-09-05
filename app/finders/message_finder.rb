class MessageFinder
  def initialize(conversation, params)
    @conversation = conversation
    @params = params
  end

  def perform
    Rails.logger.info "[MessageFinder] Params: #{@params.inspect}"
    Rails.logger.info "[MessageFinder] Conversation ID: #{@conversation.id}, Contact ID: #{@conversation.contact_id}"
    
    begin
      # Если это объединенный разговор, автоматически включаем объединение сообщений
      if @conversation.respond_to?(:is_merged) && @conversation.is_merged
        Rails.logger.info "[MessageFinder] Auto-enabling merge for merged conversation #{@conversation.id}"
        result = merged_contact_messages
      elsif (@params[:merge_contact_conversations] == 'true' || @params[:merge_contact_conversations] == true) && @conversation.contact_id.present?
        Rails.logger.info "[MessageFinder] Merging contact conversations for contact #{@conversation.contact_id}"
        result = merged_contact_messages
      elsif contact_has_multiple_inboxes?
        # Heuristic: contact mapped to multiple inboxes in the same account
        Rails.logger.info "[MessageFinder] Contact has multiple inboxes; using merged messages for conversation #{@conversation.id}"
        result = merged_contact_messages
      else
        Rails.logger.info "[MessageFinder] Using regular messages"
        result = current_messages
      end
      
      Rails.logger.info "[MessageFinder] Returning #{result.size} messages"
      result
    rescue StandardError => e
      Rails.logger.error "[MessageFinder] Error in perform: #{e.class}: #{e.message}"
      Rails.logger.error "[MessageFinder] Backtrace: #{e.backtrace.first(10).join("\n")}"
      raise e
    end
  end

  private

  def conversation_messages
  @conversation.messages.includes(:attachments, :sender, :inbox, sender: { avatar_attachment: [:blob] })
  end

  def merged_contact_messages
    begin
      # Получаем все разговоры для этого контакта
      contact_conversations = Conversation.where(
        contact_id: @conversation.contact_id,
        account_id: @conversation.account_id
      )
      
      Rails.logger.info "[MessageFinder] Found #{contact_conversations.count} conversations for contact #{@conversation.contact_id}"
      Rails.logger.info "[MessageFinder] Conversation IDs: #{contact_conversations.pluck(:id)}"
      
      # Получаем сообщения из всех разговоров контакта
      all_contact_messages = Message.joins(:conversation)
        .where(conversation: contact_conversations)
        .includes(:attachments, :conversation, :inbox)

      Rails.logger.info "[MessageFinder] Total messages found across all conversations: #{all_contact_messages.count}"
      
      if @params[:filter_internal_messages].present?
        Rails.logger.info "[MessageFinder] Filtering internal messages"
        all_contact_messages = all_contact_messages.where.not('private = ? OR message_type = ?', true, 2)
        Rails.logger.info "[MessageFinder] Messages after filtering: #{all_contact_messages.count}"
      end
      
      result = if @params[:after].present? && @params[:before].present?
        Rails.logger.info "[MessageFinder] Using after/before range: after=#{@params[:after]}, before=#{@params[:before]}"
        all_contact_messages.reorder('messages.created_at asc').where('messages.id >= ? AND messages.id < ?', @params[:after].to_i, @params[:before].to_i).limit(1000)
      elsif @params[:before].present?
        Rails.logger.info "[MessageFinder] Using before: #{@params[:before]}"
        all_contact_messages.reorder('messages.created_at desc').where('messages.id < ?', @params[:before].to_i).limit(20).reverse
      elsif @params[:after].present?
        Rails.logger.info "[MessageFinder] Using after: #{@params[:after]}"
        all_contact_messages.reorder('messages.created_at asc').where('messages.id > ?', @params[:after].to_i).limit(100)
      else
        Rails.logger.info "[MessageFinder] Using default query (last 20 messages)"
        # Fetch a larger window by default for merged conversations to reduce
        # the chance of missing relevant backdated messages on initial load.
        all_contact_messages.reorder('messages.created_at desc').limit(50).reverse
      end
      
      Rails.logger.info "[MessageFinder] Returning #{result.count} merged messages"
      result.each do |msg|
        Rails.logger.info "[MessageFinder] Message ID: #{msg.id}, Content: #{msg.content&.truncate(50)}, Conversation: #{msg.conversation_id}, Created: #{msg.created_at}"
      end
      result
    rescue StandardError => e
      Rails.logger.error "[MessageFinder] Error in merged_contact_messages: #{e.class}: #{e.message}"
      Rails.logger.error "[MessageFinder] Backtrace: #{e.backtrace.first(10).join("\n")}"
      raise e
    end
  end

  def contact_has_multiple_inboxes?
    begin
      return false unless @conversation&.contact_id && @conversation&.account_id
      contact = @conversation.contact
      return false unless contact
      # Count only contact_inboxes that belong to the same account (through inbox.account_id)
      inbox_ids = contact.contact_inboxes.joins(:inbox).where(inboxes: { account_id: @conversation.account_id }).pluck(:inbox_id).uniq
      inbox_ids.length > 1
    rescue StandardError => e
      Rails.logger.warn "[MessageFinder] contact_has_multiple_inboxes? failed: #{e.message}"
      false
    end
  end

  def messages
    return conversation_messages if @params[:filter_internal_messages].blank?

    conversation_messages.where.not('private = ? OR message_type = ?', true, 2)
  end

  def current_messages
    if @params[:after].present? && @params[:before].present?
      messages_between(@params[:after].to_i, @params[:before].to_i)
    elsif @params[:before].present?
      messages_before(@params[:before].to_i)
    elsif @params[:after].present?
      messages_after(@params[:after].to_i)
    else
      messages_latest
    end
  end

  def messages_after(after_id)
    messages.reorder('created_at asc').where('id > ?', after_id).limit(100)
  end

  def messages_before(before_id)
    messages.reorder('created_at desc').where('id < ?', before_id).limit(20).reverse
  end

  def messages_between(after_id, before_id)
    messages.reorder('created_at asc').where('id >= ? AND id < ?', after_id, before_id).limit(1000)
  end

  def messages_latest
    messages.reorder('created_at desc').limit(20).reverse
  end
end
