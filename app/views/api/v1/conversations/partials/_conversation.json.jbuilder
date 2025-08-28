# TODO: Move this into models jbuilder
# Currently the file there is used only for search endpoint.
# Everywhere else we use conversation builder in partials folder

json.meta do
  json.sender do
  # Include contact_inboxes so the frontend can show available channels per contact
  json.partial! 'api/v1/models/contact', formats: [:json], resource: conversation.contact, with_contact_inboxes: true
  end
  
  # Для объединенных разговоров показываем информацию о всех каналах
  if conversation.respond_to?(:is_merged) && conversation.is_merged
    json.channel "merged" # Указываем что это объединенный канал
    json.all_channels do
      json.array! conversation.merged_conversations do |conv|
        json.id conv.inbox.id
        json.name conv.inbox.name
        json.channel_type conv.inbox.channel_type
      end
    end
  else
    json.channel conversation.inbox.try(:channel_type)
  end
  
  if conversation.assignee&.account
    json.assignee do
      json.partial! 'api/v1/models/agent', formats: [:json], resource: conversation.assignee
    end
  end
  if conversation.team.present?
    json.team do
      json.partial! 'api/v1/models/team', formats: [:json], resource: conversation.team
    end
  end
  json.hmac_verified conversation.contact_inbox&.hmac_verified
  
  # Добавляем информацию об объединенном разговоре
  if conversation.respond_to?(:is_merged) && conversation.is_merged
    json.is_merged true
    json.merged_inbox_ids conversation.merged_inbox_ids
    json.merged_conversations_count conversation.merged_conversations.length
  else
    json.is_merged false
  end
end

json.id conversation.display_id
# Для объединенных разговоров показываем последнее сообщение из всех разговоров
if conversation.respond_to?(:is_merged) && conversation.is_merged
  all_messages = conversation.messages.select { |msg| msg.account_id == conversation.account_id }
  if all_messages.any?
    # Берем последнее сообщение по времени создания
    last_message = all_messages.max_by(&:created_at)
    json.messages [last_message.try(:push_event_data)]
  else
    json.messages []
  end
else
  if conversation.messages.where(account_id: conversation.account_id).last.blank?
    json.messages []
  else
    json.messages [
      conversation.messages.where(account_id: conversation.account_id)
                  .includes([{ attachments: [{ file_attachment: [:blob] }] }]).last.try(:push_event_data)
    ]
  end
end

json.account_id conversation.account_id
json.uuid conversation.uuid
json.additional_attributes conversation.additional_attributes
json.agent_last_seen_at conversation.agent_last_seen_at.to_i
json.assignee_last_seen_at conversation.assignee_last_seen_at.to_i
json.can_reply conversation.can_reply?
json.contact_last_seen_at conversation.contact_last_seen_at.to_i
json.custom_attributes conversation.custom_attributes
json.inbox_id conversation.inbox_id
json.preferred_inbox_id conversation.try(:preferred_inbox_id)
json.labels conversation.cached_label_list_array
json.muted conversation.muted?
json.snoozed_until conversation.snoozed_until
json.status conversation.status
json.created_at prefer_external_time(conversation.additional_attributes['external_created_at'], conversation.created_at).to_i
json.updated_at conversation.updated_at.to_f
json.timestamp Conversations::EventDataPresenter.new(conversation).send(:effective_last_message_time).to_i
json.first_reply_created_at conversation.first_reply_created_at.to_i
# Для объединенных разговоров используем переопределенный метод unread_count
if conversation.respond_to?(:is_merged) && conversation.is_merged
  json.unread_count conversation.unread_count
else
  json.unread_count conversation.unread_incoming_messages.count
end

# Для объединенных разговоров обрабатываем массив сообщений
if conversation.respond_to?(:is_merged) && conversation.is_merged
  # Для объединенных разговоров messages - это массив
  non_activity_messages = conversation.messages.select { |msg| msg.account_id == conversation.account_id && !msg.activity? }
  json.last_non_activity_message non_activity_messages.first&.push_event_data
else
  json.last_non_activity_message conversation.messages.where(account_id: conversation.account_id).non_activity_messages.first.try(:push_event_data)
end
json.last_activity_at Conversations::EventDataPresenter.new(conversation).send(:effective_last_message_time).to_i
json.priority conversation.priority
json.waiting_since conversation.waiting_since.to_i.to_i
json.sla_policy_id conversation.sla_policy_id
json.auto_translate_enabled conversation.auto_translate_enabled?
json.auto_translate_language conversation.auto_translate_language
json.partial! 'enterprise/api/v1/conversations/partials/conversation', conversation: conversation if ChatwootApp.enterprise?
