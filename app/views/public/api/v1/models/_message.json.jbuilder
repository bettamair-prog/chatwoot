json.id resource.id
json.content resource.content
json.message_type resource.message_type_before_type_cast
json.content_type resource.content_type
json.content_attributes resource.content_attributes
# Use external_created_at from content_attributes if available & valid
json.created_at prefer_external_time(resource.content_attributes&.dig('external_created_at'), resource.created_at).to_i
json.conversation_id resource.conversation.display_id
json.attachments resource.attachments.map(&:push_event_data) if resource.attachments.present?
json.sender resource.sender.push_event_data if resource.sender
