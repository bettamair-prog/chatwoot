class Conversations::EventDataPresenter < SimpleDelegator
  include TimeSanitizerHelper
  def push_data
    {
      additional_attributes: additional_attributes,
      can_reply: can_reply?,
      channel: inbox.try(:channel_type),
      contact_inbox: contact_inbox,
      id: display_id,
      inbox_id: inbox_id,
      messages: push_messages,
      labels: label_list,
      meta: push_meta,
      status: status,
      custom_attributes: custom_attributes,
      snoozed_until: snoozed_until,
      unread_count: unread_incoming_messages.count,
      first_reply_created_at: first_reply_created_at,
      priority: priority,
      waiting_since: waiting_since.to_i,
      **push_timestamps
    }
  end

  private

  def push_messages
    msgs = messages
    last_msg = nil

    if msgs.respond_to?(:order)
      # ActiveRecord association/collection
      last_msg = msgs.order(:created_at).last
    elsif msgs.is_a?(Array)
      # Plain array (eg. merged conversation). Pick by effective timestamp.
      last_msg = msgs.max_by do |m|
        ext = m.respond_to?(:content_attributes) ? m.content_attributes&.dig('external_created_at') : nil
        t = prefer_external_time(ext, m.respond_to?(:created_at) ? m.created_at : nil)
        t || Time.at(0)
      end
    end

    [last_msg&.push_event_data].compact
  end

  def push_meta
    {
      sender: contact.push_event_data,
      assignee: assignee&.push_event_data,
      team: team&.push_event_data,
      hmac_verified: contact_inbox&.hmac_verified
    }
  end

  def push_timestamps
    # Use external_created_at from additional_attributes if available, otherwise use created_at
  effective_created_at = prefer_external_time(additional_attributes['external_created_at'], created_at)

    {
      agent_last_seen_at: agent_last_seen_at.to_i,
      contact_last_seen_at: contact_last_seen_at.to_i,
      last_activity_at: last_activity_at.to_i,
      timestamp: effective_last_message_time.to_i,
      created_at: effective_created_at.to_i,
      updated_at: updated_at.to_f
    }
  end

  private

  def effective_last_message_time
    msgs = messages

    last_message = if msgs.respond_to?(:order)
                     # For AR collections, pick by created_at to reflect chronological last
                     msgs.order(:created_at).last
                   elsif msgs.is_a?(Array)
                     # For arrays (merged), compute by effective time (external_created_at fallback)
                     msgs.max_by do |m|
                       ext = m.content_attributes&.dig('external_created_at')
                       t = prefer_external_time(ext, m.created_at)
                       t || Time.at(0)
                     end
                   else
                     nil
                   end

    external = last_message&.content_attributes&.dig('external_created_at')
    prefer_external_time(external, last_message&.created_at || last_activity_at)
  end
end
Conversations::EventDataPresenter.prepend_mod_with('Conversations::EventDataPresenter')
