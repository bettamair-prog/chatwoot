class Api::V1::Accounts::Conversations::MessagesController < Api::V1::Accounts::Conversations::BaseController
  before_action :ensure_api_inbox, only: :update

  def index
    Rails.logger.info "[MessagesController] index called with params: #{params.inspect}"
    Rails.logger.info "[MessagesController] conversation_id: #{@conversation.id}, contact_id: #{@conversation.contact_id}"
    
    begin
      if should_show_merged_view?
        Rails.logger.info "[MessagesController] Using merged view for conversation #{@conversation.id}"
        @messages = fetch_merged_messages
        # annotate @conversation so views/meta can expose merged hints
        annotate_conversation_as_merged!(@conversation)
      else
        @messages = message_finder.perform
      end
      Rails.logger.info "[MessagesController] Successfully retrieved #{@messages.size} messages"
    rescue StandardError => e
      Rails.logger.error "[MessagesController] Error in index: #{e.class}: #{e.message}"
      Rails.logger.error "[MessagesController] Backtrace: #{e.backtrace.first(10).join("\n")}"
      raise e
    end
  end

  def create
    user = Current.user || @resource
  # Only pass raw params to builder; builder handles safe parsing for content_attributes
  Rails.logger.info("[MessagesController] create called for conversation=#{@conversation.id} by user=#{user&.id} type=#{params[:message_type]} private=#{params[:private]} content_len=#{params[:content].to_s.length}")
  mb = Messages::MessageBuilder.new(user, @conversation, params)
  @message = mb.perform
  rescue StandardError => e
  Rails.logger.error "[MessagesController] create failed: #{e.class}: #{e.message}\n#{e.backtrace.first(8).join("\n")}"
  render_could_not_create_error(e.message)
  end

  def update
    Messages::StatusUpdateService.new(message, permitted_params[:status], permitted_params[:external_error]).perform
    @message = message
  end

  def destroy
    ActiveRecord::Base.transaction do
  # Do not replace original content with a placeholder. Just mark as deleted and remove attachments.
  merged_attrs = (message.content_attributes.is_a?(Hash) ? message.content_attributes : {}).merge('deleted' => true)
  message.update!(content_attributes: merged_attrs)
      message.attachments.destroy_all
    end
  end

  def retry
    return if message.blank?

    service = Messages::StatusUpdateService.new(message, 'sent')
    service.perform
    message.update!(content_attributes: {})
    ::SendReplyJob.perform_later(message.id)
  rescue StandardError => e
    render_could_not_create_error(e.message)
  end

  def translate
  Rails.logger.info("[Translate] request account=#{Current.account&.id} conversation=#{@conversation&.id} message_id=#{params[:id]} target_language=#{params[:target_language]}")
    # If a pre-translated text is provided, persist it directly and return
    if params[:translated_content].present?
      lang = (permitted_params[:target_language].presence || 'ru').to_s
      content = params[:translated_content].to_s
  translations = (message.translations || {}).merge(lang => content)
  # Save translations; model will emit message.updated which the UI listens to
  # WebhookListener will suppress API-inbox webhooks for translation-only updates
  message.update!(translations: translations)
      render json: { id: message.id, content: content, translations: message.translations }
      return
    end
    if already_translated_content_available?
      content = message.translations[permitted_params[:target_language]]
      render json: { id: message.id, content: content, translations: message.translations }
      return
    end

    # Always go through our LangFlow translation service as requested
    translated_content = nil
    begin
      lang = (permitted_params[:target_language].presence || 'ru').to_s
      endpoint_type = 'translate_spanish_to_russian'
      Rails.logger.info "🎯 Message translation: Using endpoint_type: #{endpoint_type} for target_language: #{lang}"
      
      # Используем специфичный endpoint для перевода существующих сообщений (Spanish -> Russian)
      result = LangflowService.new(
        message: message, 
        target_language: lang,
        endpoint_type: endpoint_type
      ).call
      if result[:success]
        translated_content = result[:output]
      else
        Rails.logger.error "Langflow translation failed: #{result[:error]}"
      end
    rescue StandardError => e
      Rails.logger.error "Langflow provider failed: #{e.message}"
    end

    if translated_content.present?
      # Always write to the standard translations accessor (backed by content_attributes)
      lang = (permitted_params[:target_language].presence || 'ru').to_s
  translations = (message.translations || {}).merge(lang => translated_content)
  message.update!(translations: translations)
    end

  render json: { id: message.id, content: translated_content, translations: message.translations }
  end

  private

  def message
    @message ||= @conversation.messages.find(permitted_params[:id])
  end

  def message_finder
    # Provide only params we care about to the finder
    allowed = params.permit(:before, :after, :merge_contact_conversations, :filter_internal_messages)
    @message_finder ||= MessageFinder.new(@conversation, allowed)
  end

  def permitted_params
  params.permit(:id, :target_language, :status, :external_error, :translated_content)
  end

  def already_translated_content_available?
    message.translations.present? && message.translations[permitted_params[:target_language]].present?
  end

  # API inbox check
  def ensure_api_inbox
    # Only API inboxes can update messages
    render json: { error: 'Message status update is only allowed for API inboxes' }, status: :forbidden unless @conversation.inbox.api?
  end

  # ----- merged view helpers -----
  def should_show_merged_view?
    return true if params[:merged_view] == 'true'
    begin
      ci_count = @conversation.contact.contact_inboxes.joins(:inbox).where(inboxes: { account_id: @conversation.account_id }).count
      ci_count > 1
    rescue StandardError
      false
    end
  end

  def fetch_merged_messages
    # Delegate to finder with merge flag to reuse consistent cursor logic
    allowed = params.permit(:before, :after, :filter_internal_messages)
    MessageFinder.new(@conversation, allowed.merge(merge_contact_conversations: true)).perform
  end

  def annotate_conversation_as_merged!(conversation)
    begin
      contact = conversation.contact
      inbox_ids = contact.contact_inboxes.joins(:inbox).where(inboxes: { account_id: conversation.account_id }).pluck(:inbox_id).uniq
      conversation.define_singleton_method(:is_merged) { true }
      conversation.define_singleton_method(:merged_inbox_ids) { inbox_ids }
      # Provide merged_conversations for views that may list channels
      all_conversations = Conversation.where(contact_id: contact.id, account_id: conversation.account_id)
      conversation.define_singleton_method(:merged_conversations) { all_conversations.to_a }
      # Unread across all
      total_unread = all_conversations.sum { |c| c.unread_incoming_messages.count }
      conversation.define_singleton_method(:unread_count) { total_unread }
    rescue StandardError => e
      Rails.logger.warn "[MessagesController] annotate_conversation_as_merged! failed: #{e.message}"
    end
  end
end
