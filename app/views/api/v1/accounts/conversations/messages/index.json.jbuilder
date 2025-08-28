json.meta do
  json.labels @conversation.cached_label_list_array
  json.additional_attributes @conversation.additional_attributes
  json.contact @conversation.contact.push_event_data
  json.assignee @conversation.assignee.push_event_data if @conversation.assignee.present?
  json.agent_last_seen_at @conversation.agent_last_seen_at
  json.assignee_last_seen_at @conversation.assignee_last_seen_at

  # Expose merged-conversation hints so the UI can decide to fetch messages across inboxes
  begin
    contact_inbox_count = @conversation.contact.contact_inboxes.where(account: @conversation.account).count
    is_merged = false
    if @conversation.respond_to?(:is_merged)
      is_merged = !!@conversation.is_merged
    else
      # Fallback heuristic: multiple contact_inboxes in the same account implies merged view
      is_merged = contact_inbox_count > 1
    end
    json.is_merged is_merged
    if is_merged
      merged_ids = if @conversation.respond_to?(:merged_inbox_ids)
        @conversation.merged_inbox_ids
      else
        @conversation.contact.contact_inboxes.where(account: @conversation.account).pluck(:inbox_id)
      end
      json.merged_inbox_ids merged_ids
      json.merged_conversations_count merged_ids.length
    end
  rescue StandardError
    # Be resilient if any association is missing
  end
end

json.payload do
  json.array! @messages do |message|
    json.partial! 'api/v1/models/message', message: message
  end
end
