json.id message.id
json.content message.content
json.message_type message.message_type_before_type_cast
json.content_type message.content_type
json.source_id message.source_id
json.inbox_id message.inbox_id
json.conversation_id message.conversation.try(:display_id)
# Use external_created_at from content_attributes if available & valid
json.created_at prefer_external_time(message.content_attributes&.dig('external_created_at'), message.created_at).to_i
json.sender message.sender.push_event_data if message.sender
json.inbox do
  json.partial! 'inbox', formats: [:json], inbox: message.inbox if message.inbox.present? && message.try(:inbox).present?
end
