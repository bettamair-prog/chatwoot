json.id message.id
json.content message.content
json.inbox_id message.inbox_id
json.echo_id message.echo_id if message.echo_id
json.conversation_id message.conversation.display_id
json.message_type message.message_type_before_type_cast
json.content_type message.content_type
json.status message.status
json.content_attributes message.content_attributes
json.translations message.translations
# Use external_created_at from content_attributes if available & valid
json.created_at prefer_external_time(message.content_attributes&.dig('external_created_at'), message.created_at).to_i
json.private message.private
json.source_id message.source_id
json.sender message.sender.push_event_data if message.sender
json.attachments message.attachments.map(&:push_event_data) if message.attachments.present?

# Добавляем информацию об inbox для отображения каналов
if message.inbox.present?
  json.inbox do
    json.id message.inbox.id
    json.name message.inbox.name
    json.channel_type message.inbox.channel_type
    # Добавляем api_medium для API каналов
    if message.inbox.channel_type == 'Channel::Api'
      json.api_medium message.inbox.channel.api_medium
    end
  end
end
